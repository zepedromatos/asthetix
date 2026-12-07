# Staging on Clever Cloud (T0.8)

Staging holds **synthetic data only**. Region: Paris (`par`). Production moves to the HDS zone later (ADR-03); this runbook covers staging.

## One-time setup (needs the Clever Cloud account)

```bash
npm i -g clever-tools
clever login

# App + add-ons (EU, Paris)
clever create --type elixir --region par asthetix-staging
clever addon create postgresql-addon --plan xs_sml --region par --link asthetix-staging asthetix-staging-pg
# Cellar (S3) arrives with photo uploads in M2:
# clever addon create cellar-addon --plan s --region par --link asthetix-staging asthetix-staging-cellar

# Runtime
clever env set CC_ELIXIR_VERSION 1.20              # Elixir 1.20 / OTP 29, matches .tool-versions
clever env set CC_MIX_BUILD_GOAL cc.build          # compile + assets
clever env set CC_PHOENIX_RUN_ECTO_MIGRATE true    # mix ecto.migrate before start
clever env set CC_HEALTH_CHECK_PATH /healthz
clever env set MIX_ENV prod
clever env set PHX_SERVER true

# App config
clever env set SECRET_KEY_BASE "$(openssl rand -base64 48)"
clever env set PHX_HOST <app-id>.cleverapps.io     # or the staging domain
clever env set PLATFORM_ADMIN_EMAILS you@example.com
clever env set STAGING_MAILBOX_PASSWORD "$(openssl rand -base64 24)"   # user: staging
clever env set MAIL_FROM no-reply@<staging-domain>
```

`POSTGRESQL_ADDON_URI` is injected by the linked add-on, and `config/runtime.exs` reads it. Try `DATABASE_SSL=true` once; keep it if the connection works with certificate verification.

## Automatic deploys

Each green CI run on `main` deploys through `.github/workflows/deploy-staging.yml`. Add these in GitHub → Settings → Secrets and variables → Actions:
- secrets `CLEVER_TOKEN`, `CLEVER_SECRET` (from `~/.config/clever-cloud/clever-tools.json` after `clever login`, or a dedicated API token);
- variable `CLEVER_APP_ID` (`app_…`, from `clever applications`).

Until those exist, the workflow skips itself.

## Database role check (T0.3 → ADR-11)

Run once with `clever addon` credentials (`psql "$POSTGRESQL_ADDON_URI"`):

```sql
SELECT rolsuper, rolbypassrls, rolcreaterole FROM pg_roles WHERE rolname = current_user;
CREATE ROLE asthetix_probe NOLOGIN;  -- does the add-on allow it?
DROP ROLE IF EXISTS asthetix_probe;
```

- `rolsuper` or `rolbypassrls` true → the app refuses to boot (`Asthetix.DbGuard`); escalate to Clever Cloud support.
- `CREATE ROLE` fails → keep the single role + `FORCE ROW LEVEL SECURITY` (current design) and record that in ADR-11.
- `CREATE ROLE` works → ADR-11 decides whether to split into `asthetix_owner` (migrations) and `asthetix_app` (runtime).

## M0 acceptance on staging

1. Register at `https://<PHX_HOST>/users/register`; open the email at `/staging/mailbox` (user `staging`).
2. Log in from a second browser → a "New sign-in" email appears in the mailbox.
3. `/platform/errors` opens for the `PLATFORM_ADMIN_EMAILS` user and returns 404 for anyone else.
4. The RLS and insert-only guarantees are covered by CI (`db_guarantees_test.exs`); the DB role check above confirms they hold on the add-on.
