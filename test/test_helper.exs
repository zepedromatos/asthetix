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

Ecto.Adapters.SQL.Sandbox.mode(Asthetix.Repo, :manual)
