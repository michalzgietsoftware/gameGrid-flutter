# 0024 Platform admin role and admin panel

**Date:** 2026-12-29 | **Decided by:** owner | **Specs:** S143, S144 | **Amended by:** [0025](0025-no-admin-email-change.md) (no e-mail change; the audit log holds no personal values) | **Amends:** [0023](0023-account-roles-granted-by-the-platform-owner.md) (roles are granted only in the SQL editor; there is no admin screen)

## Context

Since v0.9.1 (decision 0023) the platform owner grants the account roles `organizer`, `team_owner` and `referee` with `admin_set_account_role` in the SQL editor of each hosted project. Finding an account, seeing its roles, helping a user who forgot their password and correcting a name or an e-mail address all need SQL or the Supabase dashboard.

## Decision

- **A new account role `platform_admin`** (in `user_capabilities`, like the other account roles). It is granted only in the database by the owner (`admin_set_account_role` in the SQL editor), never from the app. For now the owner is the only admin.
- **An admin panel in the app** at `/admin`, with tabs. Only an account with `platform_admin` sees it and its menu entry. The first tabs are Users (search the registered accounts, see one account, grant and revoke the account roles `organizer`, `team_owner` and `referee`) and Activity (the admin audit log).
- **Account actions for the admin** (S144): send the user a password reset link, change the user's full name (the e-mail change was removed by 0025). The admin never sets or sees a password.
- **The database and the server enforce it.** Every admin RPC checks `platform_admin` in SQL; the password reset runs in an Edge Function that checks the caller's role before it uses the service-role key, which stays on the server. Hiding the panel is only the mirror.
- **Every admin action is logged** in `admin_audit_log` (who, which action, which account, what changed, when). Only admins read it; no client writes it directly.

## Reasoning

- One more account role reuses `user_capabilities`, `has_capability` and `my_account_roles`, so the app learns about the admin the same way it learns about the other roles.
- A reset link keeps the password a secret of the user; a password set by the admin would have to be sent somehow and would let the admin sign in as the user.
- `platform_admin` cannot be granted from the panel, so a compromised admin session cannot create more admins.
- The audit log answers "who changed this account" for support and for data protection (GDPR accountability).

## Consequences

- The owner grants `platform_admin` to their own account once per hosted project in the SQL editor (`hitl-todo.md`).
- The reset link uses Supabase Auth mail; until the test and production projects have SMTP, the built-in mailer and its limits apply (`hitl-todo.md`, S104).
- A later password reset request queue, account deletion by the admin or more tabs need their own specs.
