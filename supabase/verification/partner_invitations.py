"""Exercise invitation RPCs using local Supabase Auth sessions and PostgreSQL."""

import json
import os
import secrets
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from concurrent.futures import ThreadPoolExecutor

from concurrent_memberships import ENV, sql, transaction_holding


BASE = os.environ["SUPABASE_LOCAL_URL"].rstrip("/")
PUBLIC_KEY = os.environ["SUPABASE_LOCAL_PUBLIC_KEY"]
ADMIN_KEY = os.environ["SUPABASE_LOCAL_ADMIN_KEY"]
LOOPBACK = {"127.0.0.1", "localhost", "::1"}


def request(path, token=None, method="GET", data=None, key=PUBLIC_KEY):
    headers = {"apikey": key, "content-type": "application/json"}
    if token:
        headers["authorization"] = "Bearer " + token
    req = urllib.request.Request(
        BASE + path, headers=headers, method=method,
        data=None if data is None else json.dumps(data).encode(),
    )
    try:
        with urllib.request.urlopen(req, timeout=25) as response:
            body = response.read()
            return response.status, json.loads(body) if body else None
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read())


def rpc(function, token=None, **params):
    return request("/rest/v1/rpc/" + function, token, "POST", params)


def ok(result):
    status, body = result
    if status not in (200, 201, 204):
        raise AssertionError(f"Unexpected HTTP {status}, code {body.get('code')}")
    return body


def denied(result, code):
    status, body = result
    assert status >= 400 and body.get("code") == code, (status, body.get("code"))


def login(email, password):
    return ok(request(
        "/auth/v1/token?grant_type=password", method="POST",
        data={"email": email, "password": password},
    ))["access_token"]


def address():
    return uuid.uuid4().hex + "@example.invalid"


def invitation_status(rows, invitation):
    return next(row["status"] for row in rows if row["id"] == invitation)


def concurrent_accept(workspace, first, second):
    with transaction_holding(
        f"select 1 from public.couples where id = '{workspace}' for update;"
    ) as holder, ThreadPoolExecutor(max_workers=2) as pool:
        futures = [
            pool.submit(rpc, "accept_partner_invitation", token, invitation_id=invitation)
            for token, invitation in (first, second)
        ]
        # Observe both PostgREST transactions waiting before releasing the row.
        deadline = time.monotonic() + 8
        while time.monotonic() < deadline:
            waiting = sql(
                "select count(*) from pg_stat_activity where pid <> pg_backend_pid() "
                "and query ilike '%accept_partner_invitation%' "
                "and cardinality(pg_blocking_pids(pid)) > 0;"
            )
            if int(waiting) >= 2:
                break
            if any(future.done() for future in futures):
                raise AssertionError("An acceptance returned before the workspace lock was released")
            time.sleep(0.1)
        else:
            raise AssertionError("Both acceptance requests did not reach the workspace lock")
        holder.communicate("commit;\n\\q\n", timeout=10)
        assert holder.returncode == 0
        results = [future.result(timeout=15) for future in futures]
    assert sum(status == 200 and body == workspace for status, body in results) == 1
    assert sum(status >= 400 and body.get("code") == "P0703" for status, body in results) == 1
    return 0 if results[0][0] == 200 else 1


def main():
    if (urllib.parse.urlsplit(BASE).hostname not in LOOPBACK
            or ENV["PGHOST"] not in LOOPBACK or ENV.get("PGHOSTADDR") or ENV.get("PGSERVICE")):
        raise SystemExit("Use a disposable localhost Supabase stack")
    users = []

    def account(email=None, name="Fixture"):
        email = email or address()
        password = secrets.token_urlsafe(30)
        user = ok(request(
            "/auth/v1/admin/users", ADMIN_KEY, "POST",
            {"email": email, "password": password, "email_confirm": True,
             "user_metadata": {"display_name": name}},
            ADMIN_KEY,
        ))
        uid = str(uuid.UUID(user["id"]))
        users.append(uid)
        return uid, login(email, password), email, password

    try:
        owner_id, owner, owner_email, _ = account(name="Owner fixture")
        owner_workspace = ok(rpc("create_couple", owner, workspace_name="Invited home"))
        guest_email = address()

        def invite(email):
            return rpc("create_partner_invitation", owner, workspace_id=owner_workspace, recipient_email=email)

        def outgoing():
            return ok(rpc("load_outgoing_partner_invitations", owner, workspace_id=owner_workspace))

        def incoming(token):
            return ok(rpc("load_incoming_partner_invitations", token))

        def accept(token, invitation):
            return rpc("accept_partner_invitation", token, invitation_id=invitation)

        invitation = ok(invite("  " + guest_email.upper() + "  "))
        assert outgoing()[0]["invited_email"] == guest_email
        denied(invite(guest_email), "23505")
        denied(invite(owner_email), "P0701")
        denied(invite("invalid-address"), "22023")
        denied(request("/rest/v1/invitations?select=id"), "42501")

        guest_id, guest, _, guest_password = account(guest_email, "Guest fixture")
        assert [row["id"] for row in incoming(guest)] == [invitation]
        assert incoming(guest)[0]["inviter_name"] == "Owner fixture"
        outsider_id, outsider, outsider_email, outsider_password = account()
        assert incoming(outsider) == []
        denied(accept(outsider, invitation), "42501")
        denied(rpc("load_outgoing_partner_invitations", outsider, workspace_id=owner_workspace), "42501")
        denied(rpc("load_workspace_partner_name", outsider, workspace_id=owner_workspace), "42501")
        denied(rpc("create_partner_invitation", outsider, workspace_id=owner_workspace,
                   recipient_email=address()), "42501")
        denied(request("/rest/v1/invitations?select=id", outsider), "42501")
        assert ok(request(f"/rest/v1/couples?select=id&id=eq.{owner_workspace}", outsider)) == []
        denied(invite(outsider_email), "23505")
        ok(rpc("revoke_partner_invitation", owner, invitation_id=invitation))
        with ThreadPoolExecutor(max_workers=2) as pool:
            duplicate_results = list(pool.map(invite, [address(), address()]))
        assert sorted(status for status, _ in duplicate_results) == [200, 409]
        assert sum(isinstance(body, dict) and body.get("code") == "23505"
                   for _, body in duplicate_results) == 1
        concurrent_invite = next(body for status, body in duplicate_results if status == 200)
        ok(rpc("revoke_partner_invitation", owner, invitation_id=concurrent_invite))

        unverified_id, unverified, unverified_email, _ = account()
        unverified_invite = ok(invite(unverified_email))
        sql(f"update auth.users set email_confirmed_at=null where id='{unverified_id}';")
        denied(accept(unverified, unverified_invite), "42501")
        denied(rpc("load_incoming_partner_invitations", unverified), "42501")
        ok(rpc("revoke_partner_invitation", owner, invitation_id=unverified_invite))

        # Test existing-account invitations and independent decline/revocation.
        declined = ok(invite(outsider_email))
        ok(rpc("decline_partner_invitation", outsider, invitation_id=declined))
        assert invitation_status(outgoing(), declined) == "declined"
        revoked = ok(invite(outsider_email))
        denied(rpc("revoke_partner_invitation", outsider, invitation_id=revoked), "42501")
        ok(rpc("revoke_partner_invitation", owner, invitation_id=revoked))
        denied(accept(outsider, revoked), "P0703")
        assert invitation_status(outgoing(), revoked) == "revoked"

        expired = ok(invite(outsider_email))
        sql("update public.invitations set created_at=statement_timestamp()-interval '25 hours', "
            "expires_at=statement_timestamp()-interval '1 hour' "
            f"where id='{uuid.UUID(expired)}';")
        denied(accept(outsider, expired), "P0703")
        assert invitation_status(outgoing(), expired) == "expired"
        assert incoming(outsider) == []
        occupied_id, occupied, occupied_email, _ = account()
        ok(rpc("create_couple", occupied, workspace_name="Different home"))
        occupied_invite = ok(invite(occupied_email))
        assert incoming(occupied) == []
        denied(accept(occupied, occupied_invite), "P0704")
        ok(rpc("revoke_partner_invitation", owner, invitation_id=occupied_invite))
        invitation = ok(invite(guest_email))

        print("Pre-registration, existing account, verification, scope, duplicate, self, expiry, decline and revoke passed.", flush=True)

        concurrent_accept(owner_workspace, (guest, invitation), (guest, invitation))
        winning_token = login(guest_email, guest_password)
        memberships = f"/rest/v1/couple_members?select=role&couple_id=eq.{owner_workspace}"
        assert sorted(row["role"] for row in ok(request(memberships, winning_token))) == ["owner", "partner"]
        assert ok(request(memberships, owner)) and len(ok(request(memberships, owner))) == 2
        assert ok(rpc("load_workspace_partner_name", owner, workspace_id=owner_workspace)) == "Guest fixture"
        assert ok(rpc("load_workspace_partner_name", winning_token, workspace_id=owner_workspace)) == "Owner fixture"
        denied(accept(winning_token, invitation), "P0703")
        denied(invite(address()), "P0702")
        states = outgoing()
        assert invitation_status(states, invitation) == "accepted"
        assert invitation_status(states, occupied_invite) == "revoked"
        assert len(ok(request("/rest/v1/profiles?select=id", winning_token))) == 1
        denied(request("/rest/v1/couple_members", winning_token, "POST",
                       {"couple_id": owner_workspace, "user_id": owner_id, "role": "partner"}), "42501")
        print("Concurrent acceptance admitted one partner and preserved the two-person roster.")
    finally:
        if users:
            ids = ",".join(f"'{uid}'" for uid in users)
            sql(f"begin; delete from public.couples where created_by in ({ids}); "
                f"delete from auth.users where id in ({ids}); commit;")


if __name__ == "__main__":
    main()
