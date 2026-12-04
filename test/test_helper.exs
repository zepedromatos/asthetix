ExUnit.start()

# Unprivileged role used by RLS tests via `SET LOCAL ROLE` (see Asthetix.RLSHelpers).
# The test connection is usually a superuser, which bypasses RLS, so RLS must be
# exercised under a role without SUPERUSER/BYPASSRLS.
Asthetix.Repo.query!("""
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'asthetix_rls_tester') THEN
    CREATE ROLE asthetix_rls_tester NOLOGIN NOSUPERUSER NOBYPASSRLS;
  END IF;
END
$$;
""")

# Mirror production, where the app role owns (and so can use) every table: the
# tester gets table privileges, and RLS alone decides which rows it sees.
Asthetix.Repo.query!(
  "GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE ON ALL TABLES IN SCHEMA public TO asthetix_rls_tester"
)

Ecto.Adapters.SQL.Sandbox.mode(Asthetix.Repo, :manual)
