"""Run finance races on a disposable, migrated localhost database.

Two partners settle the same debt at the same time, retry the same settlement,
and edit the same monthly budget. The workspace row lock taken by the finance
RPCs must serialize each race so the ledger never records an overpayment or a
duplicate, and the budget keeps a single row.
"""

import os
import subprocess
import time
import uuid
from contextlib import contextmanager


PSQL = [os.environ.get("PSQL", "psql"), "-X", "-qAt", "-v", "ON_ERROR_STOP=1",
        "-v", "VERBOSITY=verbose"]
ENV = {
    **os.environ,
    "PGHOST": os.environ.get("PGHOST", "127.0.0.1"),
    "PGOPTIONS": "-c statement_timeout=20000",
    "PGCONNECT_TIMEOUT": "5",
}


def sql(statement):
    return subprocess.run(
        [*PSQL, "-c", statement], env=ENV, check=True, text=True,
        capture_output=True, timeout=25,
    ).stdout.strip()


def authenticate(user):
    return (
        "set local role authenticated; "
        f"set local request.jwt.claim.sub = '{user}'; "
        f"""set local request.jwt.claims = '{{"sub":"{user}","role":"authenticated"}}'; """
    )


@contextmanager
def transaction_holding(statement):
    with subprocess.Popen(
        PSQL, env=ENV, text=True, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    ) as process:
        try:
            process.stdin.write(f"begin;\n{statement}\nselect 'holding';\n")
            process.stdin.flush()
            for line in process.stdout:
                if line.strip() == "holding":
                    break
            else:
                raise RuntimeError("First transaction did not complete its write")
            yield process
        finally:
            if process.poll() is None:
                process.terminate()


def race(first, second, tag):
    """Holds `first` open, starts `second`, proves it waits, then commits both.

    Returns the second transaction's (exit code, stderr).
    """
    with transaction_holding(first) as holder:
        with subprocess.Popen(
            [*PSQL, "-c", f"begin; {second} commit;"],
            env={**ENV, "PGAPPNAME": tag},
            text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        ) as contender:
            try:
                for _ in range(50):
                    waiting = sql(
                        "select exists (select 1 from pg_stat_activity "
                        f"where application_name = '{tag}' "
                        "and cardinality(pg_blocking_pids(pid)) > 0);"
                    )
                    if waiting == "t":
                        break
                    if contender.poll() is not None:
                        raise RuntimeError("Second transaction exited without waiting")
                    time.sleep(0.1)
                else:
                    raise RuntimeError("Second transaction never waited on the first")
                holder.communicate("commit;\n\\q\n", timeout=10)
                if holder.returncode != 0:
                    raise RuntimeError("First transaction failed to commit")
                _, error = contender.communicate(timeout=10)
                return contender.returncode, error
            finally:
                if contender.poll() is None:
                    contender.terminate()


def main():
    if ENV["PGHOST"] not in {"127.0.0.1", "localhost", "::1"} or ENV.get("PGHOSTADDR"):
        raise SystemExit("Use a disposable localhost database")
    owner, partner = (str(uuid.uuid4()) for _ in range(2))
    ids = f"'{owner}', '{partner}'"
    rows = ", ".join(
        f"('{user}', '{user}@example.invalid', pg_catalog.now(), '{{}}')"
        for user in (owner, partner)
    )
    sql("insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) "
        f"values {rows};")
    workspace = None
    try:
        for user in (owner, partner):
            sql(f"begin; {authenticate(user)} select public.ensure_my_profile(); commit;")
        workspace = sql(
            f"begin; {authenticate(owner)} select public.create_couple('Finance race'); commit;"
        ).splitlines()[-1]
        uuid.UUID(workspace)
        sql("insert into public.couple_members (couple_id, user_id, role) "
            f"values ('{workspace}', '{partner}', 'partner');")
        # The owner owes the partner 100.00 for March 2026.
        sql(f"begin; {authenticate(owner)} select public.add_debt_balance("
            f"'{workspace}', '{uuid.uuid4()}', '2026-03-01', 10000, 0); commit;")

        def settle(user, settlement, amount):
            return (authenticate(user) + "select public.record_settlement("
                    f"'{workspace}', '{settlement}', '2026-03-01', '{owner}', {amount}, "
                    "'2026-03-20');")

        # Race 1: both partners record 60.00 against a 100.00 debt.
        code, error = race(settle(owner, uuid.uuid4(), 6000),
                           settle(partner, uuid.uuid4(), 6000), f"settle-{workspace}")
        if code == 0 or "Settlement exceeds the outstanding balance" not in error:
            raise RuntimeError("The second concurrent settlement was not rejected")
        paid = sql("select coalesce(sum(amount_minor), 0) from public.finance_settlements "
                   f"where couple_id = '{workspace}' and reverses is null;")
        if paid != "6000":
            raise RuntimeError(f"Expected 6000 settled after the race, found {paid}")
        print("Concurrent settlement race passed. One payment recorded, no overpayment.")

        # Race 2: the same settlement request submitted twice at once.
        request = uuid.uuid4()
        code, error = race(settle(owner, request, 1000), settle(partner, request, 1000),
                           f"retry-{workspace}")
        if code != 0:
            raise RuntimeError(f"Idempotent retry failed: {error}")
        count = sql("select count(*) from public.finance_settlements "
                    f"where id = '{request}';")
        if count != "1":
            raise RuntimeError("A retried settlement was recorded twice")
        print("Concurrent settlement retry passed. The request was recorded once.")

        # Race 3: both partners set the same month's household budget.
        def budget(user, amount):
            return (authenticate(user) + "select public.set_budget_plan("
                    f"'{workspace}', '2026-04-01', null, {amount}, true);")

        code, error = race(budget(owner, 500000), budget(partner, 520000),
                           f"budget-{workspace}")
        if code != 0:
            raise RuntimeError(f"Concurrent budget edit failed: {error}")
        result = sql("select count(*) || ':' || max(amount_minor) from public.household_budgets "
                     f"where couple_id = '{workspace}' and month = '2026-04-01';")
        if result != "1:520000":
            raise RuntimeError(f"Expected one budget row holding the last edit, found {result}")
        print("Concurrent budget edit passed. One row holds the last committed value.")
    finally:
        if workspace:
            sql("begin; "
                f"delete from public.finance_settlements where couple_id = '{workspace}'; "
                f"delete from public.finance_debts where couple_id = '{workspace}'; "
                f"delete from public.household_budgets where couple_id = '{workspace}'; "
                f"delete from public.couples where id = '{workspace}'; commit;")
        sql(f"delete from auth.users where id in ({ids});")


if __name__ == "__main__":
    main()
