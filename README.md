# SMYLE-volley

League admin app for amateur volleyball leagues (Flutter: Android, iOS, web; Supabase backend). Project overview and conventions: [CLAUDE.md](CLAUDE.md).

## Local development

```bash
mise run db-start        # local Supabase (Docker)
mise run run-local       # the app against it (add -- -d chrome for web)
mise run db-demo         # optional: demo leagues for UI review
```

Details: [agent_docs/environment-setup.md](agent_docs/environment-setup.md). Confirmation emails land in Mailpit at http://127.0.0.1:54324.

## Dev logins (local Supabase only)

Password for every account: `devpassword123`. These accounts exist in the local database (`supabase/seed.sql`, `supabase/demo_data.sql`) and in the test project only, where `test-demo-data.yml` loads the demo data by hand with the test password (S135, decision [0021](docs/decisions/0021-test-environment-and-promotion-flow.md)). Never create them on the production project.

| Account | Source | What you get |
|---|---|---|
| `dev-owner@example.com` | seed (`db-reset`) | 3 leagues: PLANNED, STARTED, FINISHED |
| `dev-second@example.com` | seed (`db-reset`) | 1 PLANNED league (for checking isolation between users) |
| `demo-owner@example.com` | `mise run db-demo` | 12 leagues in all statuses, long names, public leagues, 2 archived (not listed) |
| `demo-empty@example.com` | `mise run db-demo` | no leagues (empty state) |

Run `mise run db-reset` before `mise run db-test`: the public demo leagues break the pgTAP row counts.
