"""Verify the account deletion handler against disposable localhost Auth."""

import json
import os
import secrets
import urllib.error
import urllib.request
from urllib.parse import urlsplit

from partner_invitations import (
    ADMIN_KEY, BASE, ENV, LOOPBACK, PUBLIC_KEY, address, login, ok, request, rpc, sql,
)


def main():
    function_url = os.environ["SMARTCOUPLE_LOCAL_DELETE_URL"]
    if any(urlsplit(url).hostname not in LOOPBACK for url in (BASE, function_url)):
        raise SystemExit("Use only disposable localhost services")
    if ENV["PGHOST"] not in LOOPBACK or ENV.get("PGHOSTADDR") or ENV.get("PGSERVICE"):
        raise SystemExit("Use a disposable localhost database")
    users = []
    workspace = None

    def account():
        email, password = address(), secrets.token_urlsafe(30)
        user = ok(request("/auth/v1/admin/users", ADMIN_KEY, "POST", {
            "email": email, "password": password, "email_confirm": True,
            "user_metadata": {"display_name": "Deletion fixture"},
        }, ADMIN_KEY))
        users.append(user["id"])
        return user["id"], email, password, login(email, password)

    def delete_account(token, body):
        headers = {"Content-Type": "application/json", "apikey": PUBLIC_KEY}
        if token:
            headers["Authorization"] = "Bearer " + token
        payload = body if isinstance(body, bytes) else json.dumps(body).encode()
        request_http = urllib.request.Request(
            function_url, headers=headers, method="POST", data=payload,
        )
        try:
            with urllib.request.urlopen(request_http, timeout=15) as response:
                return response.status, json.load(response)["code"]
        except urllib.error.HTTPError as error:
            return error.code, json.load(error)["code"]

    try:
        owner_id, owner_email, owner_password, owner = account()
        partner_id, partner_email, partner_password, partner = account()
        workspace = ok(rpc("create_couple", owner, workspace_name="Deletion fixture"))
        invitation = ok(rpc("create_partner_invitation", owner,
                            workspace_id=workspace, recipient_email=partner_email))
        assert ok(rpc("accept_partner_invitation", partner, invitation_id=invitation)) == workspace
        ok(request("/rest/v1/expenses", owner, "POST", {
            "couple_id": workspace, "title": "Deletion fixture expense", "category": "Test",
            "amount_minor": 500, "paid_by": owner_id,
        }))
        assert delete_account(None, {"password": owner_password}) == (401, "authentication_required")
        assert delete_account(owner, b"{") == (400, "password_required")
        assert delete_account(owner, {"password": owner_password, "user_id": partner_id}) == (400, "password_required")
        assert delete_account(owner, {"password": owner_password}) == (409, "workspace_membership_exists")
        ok(rpc("leave_workspace", owner, workspace_id=workspace))
        assert delete_account(owner, {"password": "incorrect-password"}) == (403, "identity_check_failed")
        assert delete_account(owner, {"password": owner_password}) == (200, "account_deleted")
        status, visible = request(f"/rest/v1/expenses?couple_id=eq.{workspace}", owner)
        assert status in (401, 403) or (status == 200 and visible == [])
        status, _ = request(
            "/auth/v1/token?grant_type=password", method="POST",
            data={"email": owner_email, "password": owner_password},
        )
        assert status in (400, 401, 403)
        roster = ok(request(f"/rest/v1/couple_members?couple_id=eq.{workspace}", partner))
        assert len(roster) == 1 and roster[0]["user_id"] == partner_id and roster[0]["role"] == "owner"
        expenses = ok(request(f"/rest/v1/expenses?couple_id=eq.{workspace}", partner))
        assert len(expenses) == 1 and expenses[0]["amount_minor"] == 500
        assert expenses[0]["created_by"] is None and expenses[0]["paid_by"] is None
        assert delete_account(owner, {"password": owner_password}) == (401, "authentication_required")
        assert delete_account(partner, {"password": partner_password}) == (409, "workspace_membership_exists")
        ok(rpc("leave_workspace", partner, workspace_id=workspace))
        assert delete_account(partner, {"password": partner_password}) == (200, "account_deleted")
        assert sql(f"select archived_at is not null from public.couples where id='{workspace}';") == "t"
        assert sql(f"select count(*) from public.expenses where couple_id='{workspace}';") == "1"
        print("Account deletion rejected missing identity, wrong password, and a target ID.")
        print("Owner transfer, final-member archive, audit cleanup, retry rejection, and record retention passed.")
    finally:
        if workspace:
            sql(f"delete from public.expenses where couple_id='{workspace}';")
            sql(f"delete from public.couples where id='{workspace}';")
        if users:
            literals = ",".join("'" + uid + "'" for uid in users)
            sql(f"delete from auth.users where id in ({literals});")


if __name__ == "__main__":
    main()
