# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :asthetix, :scopes,
  user: [
    default: true,
    module: Asthetix.Scope,
    assign_key: :current_scope,
    access_path: [:user, :id],
    schema_key: :user_id,
    schema_type: :binary_id,
    schema_table: :users,
    test_data_fixture: Asthetix.AccountsFixtures,
    test_setup_helper: :register_and_log_in_user
  ]

config :asthetix,
  ecto_repos: [Asthetix.Repo],
  generators: [timestamp_type: :utc_datetime_usec, binary_id: true]

# UUIDv7 primary keys are generated in the app (Asthetix.Schema);
# migrations default to binary_id + microsecond UTC timestamps (spec 02).
config :asthetix, Asthetix.Repo,
  migration_primary_key: [type: :binary_id],
  migration_foreign_key: [type: :binary_id],
  migration_timestamps: [type: :utc_datetime_usec]

# UI locales (spec 01): Portuguese (Portugal) by default, English available.
config :asthetix, AsthetixWeb.Gettext, default_locale: "pt_PT"

# Error tracking stays in our own Postgres (no third-party processor; ADR-xx).
# Context is reduced to non-identifying fields by AsthetixWeb.ErrorFilter.
config :error_tracker,
  repo: Asthetix.Repo,
  otp_app: :asthetix,
  filter: AsthetixWeb.ErrorFilter

# Platform admins (operator tooling). Overridden from PLATFORM_ADMIN_EMAILS in prod.
config :asthetix, :platform_admin_emails, []

# Never log personal or secret parameters (spec 05; CLAUDE.md rule 8).
# Matching is by substring, so "token" also covers "_csrf_token".
config :phoenix, :filter_parameters, ~w(
  password secret token name email phone nif notes body batch_number
  birth address
)

# Session limits (spec 03 §1). Per-role values arrive with memberships in M1.
config :asthetix, :session_timeout, idle_minutes: 30, absolute_hours: 12

# Configure the endpoint
config :asthetix, AsthetixWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: AsthetixWeb.ErrorHTML, json: AsthetixWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Asthetix.PubSub,
  live_view: [signing_salt: "7h8yBHGk"]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :asthetix, Asthetix.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  asthetix: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.3",
  asthetix: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
