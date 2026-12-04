import Config

# Only in tests, remove the complexity from the password hashing algorithm
config :bcrypt_elixir, :log_rounds, 1

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :asthetix, Asthetix.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "asthetix_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :asthetix, AsthetixWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "nqfDuHyoFBzR1QNAk9qQHtWwFoxI1iD9BYyuhD1MZp2+b0I0bNCpeAJxOSLhXeO6",
  server: false

# In test we don't send emails
config :asthetix, Asthetix.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Session timeouts are exercised by explicit plug options in their own tests,
# so generated auth tests that move tokens back in time keep working.
config :asthetix, :session_timeout, idle_minutes: nil, absolute_hours: nil

# Tests assert English copy; pt_PT is covered by explicit locale tests.
config :asthetix, AsthetixWeb.Gettext, default_locale: "en"

config :error_tracker, enabled: false

config :asthetix, :platform_admin_emails, ["ops@example.com"]

# No progressive delay on failed logins in tests.
config :asthetix, :login_failure_delay_ms, 0

# All test requests come from 127.0.0.1; don't let the per-IP login limit
# interfere across the (async) suite. Per-email limits still apply.
config :asthetix, :ip_logins_per_minute, 1_000_000
