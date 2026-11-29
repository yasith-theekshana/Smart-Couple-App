"""Create disposable editor and reader fixtures for the local browser test."""

import os
import secrets
import subprocess
from urllib.parse import urlsplit

from partner_invitations import ADMIN_KEY, BASE, ENV, LOOPBACK, address, ok, request, sql


def main():
    if urlsplit(BASE).hostname not in LOOPBACK or ENV["PGHOST"] not in LOOPBACK:
        raise SystemExit("Use disposable localhost Supabase")
    if ENV.get("PGHOSTADDR") or ENV.get("PGSERVICE"):
        raise SystemExit("Use a disposable localhost database")
    users = []
    test_env = {
        "VITE_SUPABASE_URL": BASE,
        "VITE_SUPABASE_PUBLISHABLE_KEY": os.environ["PUBLISHABLE_KEY"],
        "SMARTCOUPLE_BROWSER_CHANNEL": os.environ.get("SMARTCOUPLE_BROWSER_CHANNEL", "chromium"),
    }
    try:
        for role in ("ADMIN", "READER"):
            email, password = address(), secrets.token_urlsafe(30)
            user = ok(request("/auth/v1/admin/users", ADMIN_KEY, "POST", {
                "email": email, "password": password, "email_confirm": True,
                "user_metadata": {"display_name": "Editorial fixture"},
            }, ADMIN_KEY))
            users.append(user["id"])
            if role == "ADMIN":
                sql(f"insert into public.admin_users (user_id) values ('{user['id']}');")
            test_env[f"SMARTCOUPLE_TEST_{role}_EMAIL"] = email
            test_env[f"SMARTCOUPLE_TEST_{role}_PASSWORD"] = password
        if os.environ.get("WSL_DISTRO_NAME"):
            test_env["WSLENV"] = ":".join(filter(None, [
                os.environ.get("WSLENV"), *test_env.keys()
            ]))
            command = ["powershell.exe", "-NoProfile", "-Command",
                       "npm.cmd run test --prefix admin-panel"]
        else:
            command = ["npm", "run", "test", "--prefix", "admin-panel"]
        subprocess.run(command, env={**os.environ, **test_env}, check=True, timeout=150)
    finally:
        if users:
            ids = ",".join("'" + uid + "'" for uid in users)
            sql(f"delete from public.relationship_articles where author_id in ({ids});")
            sql(f"delete from auth.users where id in ({ids});")


if __name__ == "__main__":
    main()
