"""Run membership races on a disposable, migrated localhost database."""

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
                raise RuntimeError("First transaction failed to acquire its seat")
            yield process
        finally:
            if process.poll() is None:
                process.terminate()


def race(first, second, tag, expected_error=None):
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
                if expected_error is None:
                    if contender.returncode != 0:
                        raise RuntimeError(f"Second transaction failed: {error}")
                elif contender.returncode == 0 or not all(
                    fragment in error for fragment in expected_error
                ):
                    raise RuntimeError(f"Expected {expected_error}, got {error}")
            finally:
                if contender.poll() is None:
                    contender.terminate()


def main():
    if ENV["PGHOST"] not in {"127.0.0.1", "localhost", "::1"} or ENV.get("PGHOSTADDR"):
        raise SystemExit("Use a disposable localhost database")
    owner, second, third = (str(uuid.uuid4()) for _ in range(3))
    ids = ", ".join(f"'{user}'" for user in (owner, second, third))
    rows = ", ".join(
        f"('{user}', '{user}@example.invalid', pg_catalog.now(), '{{}}')"
        for user in (owner, second, third)
    )
    sql("insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) "
        f"values {rows};")
    workspaces = []
    try:
        for user in (owner, second, third):
            sql(f"begin; {authenticate(user)} select public.ensure_my_profile(); commit;")

        race(
            authenticate(owner) + "select public.create_couple('Race winner');",
            authenticate(owner) + "select public.create_couple('Race contender');",
            f"create-{owner}",
            ("23505", "couple_members_one_workspace"),
        )
        workspace = sql(f"select id from public.couples where created_by = '{owner}';")
        uuid.UUID(workspace)
        workspaces.append(workspace)
        if sql(f"select count(*) from public.couple_members where user_id = '{owner}';") != "1":
            raise RuntimeError("Concurrent creation did not leave exactly one membership")
        print("Concurrent workspace creation passed. One owner membership and no orphan workspace.")

        # The foundation has no join RPC. Exercise its capacity constraint with
        # privileged fixture inserts, while ordinary client writes remain denied.
        insert = "insert into public.couple_members (couple_id, user_id, role) values "
        race(
            insert + f"('{workspace}', '{second}', 'partner');",
            insert + f"('{workspace}', '{third}', 'partner');",
            f"seat-{owner}",
            ("23505", "couple_members_one_per_role"),
        )
        if sql(f"select count(*) from public.couple_members where couple_id = '{workspace}';") != "2":
            raise RuntimeError("Concurrent partner inserts did not leave exactly two members")
        print("Concurrent partner-seat test passed. The workspace has exactly two members.")
        sql(f"delete from public.couples where id = '{workspace}';")

        for acceptance_first in (False, True):
            workspace = sql(f"begin; {authenticate(owner)} "
                            "select public.create_couple('Departure race'); commit;")
            workspaces.append(workspace)
            invitation = sql(
                f"begin; {authenticate(owner)} select public.create_partner_invitation("
                f"'{workspace}', '{second}@example.invalid'); commit;"
            )
            leave = authenticate(owner) + f"select public.leave_workspace('{workspace}');"
            accept = authenticate(second) + f"select public.accept_partner_invitation('{invitation}');"
            if acceptance_first:
                race(accept, leave, f"transfer-{workspace}")
                expected = f"{second}|f|accepted|1|1"
            else:
                race(leave, accept, f"archive-{workspace}", ("P0703",))
                expected = "|t|revoked|0|0"
            result = sql(
                "select c.created_by, c.archived_at is not null, i.status, "
                "count(m.user_id), count(m.user_id) filter "
                f"(where m.user_id = '{second}' and m.role = 'owner') "
                "from public.couples c join public.invitations i on i.couple_id = c.id "
                "left join public.couple_members m on m.couple_id = c.id "
                f"where c.id = '{workspace}' group by c.id, i.status;"
            )
            if result != expected:
                raise RuntimeError(f"Inconsistent invitation/departure result: {result}")
        print("Invitation acceptance and departure serialized in both orders.")
    finally:
        workspace_ids = ", ".join(f"'{workspace}'" for workspace in workspaces)
        workspace_filter = f" or id in ({workspace_ids})" if workspaces else ""
        sql(f"begin; delete from public.couples where created_by = '{owner}'{workspace_filter}; "
            f"delete from auth.users where id in ({ids}); commit;")


if __name__ == "__main__":
    main()
