"""Exercise household RLS, CRUD, concurrency and Broadcast on localhost."""

import json
import secrets
import time
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import urlencode, urlsplit
from uuid import UUID

from websockets.sync.client import connect

from partner_invitations import (
    ADMIN_KEY, BASE, ENV, LOOPBACK, PUBLIC_KEY, address, denied, login, ok,
    request, rpc, sql,
)


def join(socket, workspace, token):
    topic = "realtime:household:" + workspace
    payload = {
        "config": {"private": True, "broadcast": {"ack": False, "self": False},
                   "presence": {"enabled": False}, "postgres_changes": []},
        "access_token": token,
    }
    socket.send(json.dumps(["1", "1", topic, "phx_join", payload]))
    for _ in range(8):
        _, ref, _, event, reply = json.loads(socket.recv(timeout=8))
        if ref == "1" and event == "phx_reply":
            return reply["status"]
    raise AssertionError("Realtime did not acknowledge the channel join")


def broadcast(socket, table):
    def verify_payload(data):
        assert set(data) <= {"id"}, sorted(data)
        if "id" in data:
            UUID(data["id"])

    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        frame = socket.recv(timeout=max(.1, deadline - time.monotonic()))
        if isinstance(frame, bytes):
            kind, topic_size, event_size, metadata_size, encoding = frame[:5]
            assert kind == 4 and encoding == 1
            start = 5 + topic_size
            end = start + event_size
            assert frame[start:end].decode() == table
            verify_payload(json.loads(frame[end + metadata_size:]))
            return
        _, _, _, event, payload = json.loads(frame)
        if event == "broadcast":
            assert payload["event"] == table, payload["event"]
            verify_payload(payload["payload"])
            return
    raise AssertionError("No private database broadcast received")


def main():
    endpoint = urlsplit(BASE)
    if (endpoint.hostname not in LOOPBACK or ENV["PGHOST"] not in LOOPBACK
            or ENV.get("PGHOSTADDR") or ENV.get("PGSERVICE")):
        raise SystemExit("Use a disposable localhost Supabase stack")
    users = []
    workspaces = []
    tables = {
        "expenses": {"title": "Fixture expense", "category": "Food", "amount_minor": 1234},
        "shopping_items": {"title": "Fixture item", "quantity": 1.5, "category": "Food"},
        "household_tasks": {"title": "Fixture task", "due_on": "2026-11-29", "priority": "high"},
        "calendar_events": {"title": "Fixture event", "all_day": True,
                            "start_date": "2026-11-29", "end_date": "2026-11-29"},
        "household_budgets": {"month": "2026-11-01", "currency": "EUR", "amount_minor": 20000},
    }

    def account():
        email, password = address(), secrets.token_urlsafe(30)
        user = ok(request("/auth/v1/admin/users", ADMIN_KEY, "POST", {
            "email": email, "password": password, "email_confirm": True,
            "user_metadata": {"display_name": "Household fixture"},
        }, ADMIN_KEY))
        users.append(user["id"])
        return user["id"], login(email, password), email

    def workspace(token):
        result = ok(rpc("create_couple", token, workspace_name="Household fixture"))
        workspaces.append(result)
        return result

    try:
        owner_id, owner, _ = account()
        partner_id, partner, partner_email = account()
        outsider_id, outsider, _ = account()
        shared = workspace(owner)
        private = workspace(outsider)
        invitation = ok(rpc("create_partner_invitation", owner,
                            workspace_id=shared, recipient_email=partner_email))
        assert ok(rpc("accept_partner_invitation", partner, invitation_id=invitation)) == shared
        for member in (owner, partner):
            assert {row["user_id"] for row in ok(rpc("workspace_member_names", member,
                                                    workspace_id=shared))} == {owner_id, partner_id}
        denied(rpc("workspace_member_names", outsider, workspace_id=shared), "42501")

        websocket = "ws://" + endpoint.netloc + "/realtime/v1/websocket?" + urlencode({
            "apikey": PUBLIC_KEY, "vsn": "2.0.0",
        })
        with connect(websocket, open_timeout=8) as external:
            assert join(external, shared, outsider) == "error"
        with connect(websocket, open_timeout=8) as owner_socket, connect(websocket, open_timeout=8) as partner_socket:
            assert join(owner_socket, shared, owner) == "ok"
            assert join(partner_socket, shared, partner) == "ok"

            for table, fields in tables.items():
                path = "/rest/v1/" + table
                query = path + "?couple_id=eq." + shared
                foreign = path + "?couple_id=eq." + private
                denied(request(query), "42501")
                denied(request(path, method="POST", data={"couple_id": shared, **fields}), "42501")
                denied(request(path, outsider, "POST", {"couple_id": shared, **fields}), "42501")
                ok(request(path, outsider, "POST", {"couple_id": private, **fields}))
                assert ok(request(foreign, owner)) == []
                if table == "household_tasks":
                    denied(request(path, owner, "POST", {"couple_id": shared, **fields,
                                                          "assigned_to": outsider_id}), "23514")
                    fields = {**fields, "assigned_to": partner_id}
                if table == "expenses":
                    denied(request(path, owner, "POST", {"couple_id": shared, **fields,
                                                          "paid_by": outsider_id}), "23514")
                    fields = {**fields, "paid_by": partner_id}
                ok(request(path, owner, "POST", {"couple_id": shared, **fields}))
                broadcast(partner_socket, table)
                broadcast(owner_socket, table)
                rows = ok(request(query, partner))
                assert len(rows) == 1 and rows[0]["created_by"] == owner_id
                item = query + "&id=eq." + rows[0]["id"]
                assert ok(request(item, outsider)) == []
                patch = ({"completed": True} if table in ("shopping_items", "household_tasks")
                         else {"amount_minor": 22000} if table == "household_budgets"
                         else {"title": "Edited fixture"})
                ok(request(item, outsider, "PATCH", patch))
                assert ok(request(item, owner))[0] == rows[0]
                for field, value in {
                    "created_by": partner_id, "couple_id": private,
                    "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z",
                }.items():
                    denied(request(item, partner, "PATCH", {field: value}), "42501")
                ok(request(item, partner, "PATCH", patch))
                broadcast(owner_socket, table)
                broadcast(partner_socket, table)
                updated = ok(request(item, owner))[0]
                assert all(updated[key] == value for key, value in patch.items())
                if "completed" in patch:
                    assert updated["completed_by"] == partner_id and updated["completed_at"]
                ok(request(item, outsider, "DELETE"))
                assert len(ok(request(item, owner))) == 1
                ok(request(item, partner, "DELETE"))
                broadcast(owner_socket, table)
                broadcast(partner_socket, table)
                assert ok(request(item, owner)) == []

        budget = {"couple_id": shared, "month": "2026-12-01",
                  "currency": "EUR", "amount_minor": 50000}
        budget_path = "/rest/v1/household_budgets"
        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(lambda token: request(budget_path, token, "POST", budget),
                                    [owner, partner]))
        assert sorted(status for status, _ in results) == [201, 409]
        assert len(ok(request(budget_path + "?couple_id=eq." + shared, partner))) == 1
        print("Authenticated CRUD, anonymous and unrelated isolation, audit and assignment validation,")
        print("two-member private Broadcast and concurrent budget uniqueness passed.")
    finally:
        if workspaces:
            ids = ",".join("'" + uid + "'" for uid in workspaces)
            for table in tables:
                sql(f"delete from public.{table} where couple_id in ({ids});")
            sql(f"delete from public.couples where id in ({ids});")
        if users:
            ids = ",".join("'" + uid + "'" for uid in users)
            sql(f"delete from auth.users where id in ({ids});")


if __name__ == "__main__":
    main()
