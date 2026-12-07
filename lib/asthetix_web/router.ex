defmodule AsthetixWeb.Router do
  use AsthetixWeb, :router

  import AsthetixWeb.UserAuth
  import ErrorTracker.Web.Router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {AsthetixWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug AsthetixWeb.CSP
    plug AsthetixWeb.Locale
    plug :fetch_current_scope_for_user
    plug AsthetixWeb.SessionTimeout
  end

  pipeline :platform_admin do
    plug AsthetixWeb.PlatformAdmin
  end

  pipeline :staging_mailbox do
    plug AsthetixWeb.StagingMailbox
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", AsthetixWeb do
    pipe_through :browser

    get "/", PageController, :home
  end

  # Other scopes may use custom stacks.
  # scope "/api", AsthetixWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:asthetix, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard",
        metrics: AsthetixWeb.Telemetry,
        csp_nonce_assign_key: :csp_nonce

      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  # Staging only (404 unless STAGING_MAILBOX_PASSWORD is set).
  scope "/staging" do
    pipe_through [:browser, :staging_mailbox]

    forward "/mailbox", Plug.Swoosh.MailboxPreview
  end

  ## Operator tooling (platform admins only; spec 03 §platform)

  scope "/platform" do
    pipe_through [:browser, :require_authenticated_user, :platform_admin]

    error_tracker_dashboard("/errors",
      as: :platform_errors,
      on_mount: [
        {AsthetixWeb.UserAuth, :require_authenticated},
        {AsthetixWeb.PlatformAdmin, :require_platform_admin}
      ],
      csp_nonce_assign_key: :csp_nonce
    )
  end

  ## Authentication routes

  scope "/", AsthetixWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount: [{AsthetixWeb.UserAuth, :require_authenticated}] do
      live "/users/settings", UserLive.Settings, :edit
      live "/users/settings/confirm-email/:token", UserLive.Settings, :confirm_email
    end

    post "/users/update-password", UserSessionController, :update_password
  end

  scope "/", AsthetixWeb do
    pipe_through [:browser]

    live_session :current_user,
      on_mount: [{AsthetixWeb.UserAuth, :mount_current_scope}] do
      live "/users/register", UserLive.Registration, :new
      live "/users/log-in", UserLive.Login, :new
      live "/users/log-in/:token", UserLive.Confirmation, :new
    end

    post "/users/log-in", UserSessionController, :create
    get "/users/end-sessions/:token", UserEndSessionsController, :show
    post "/users/end-sessions/:token", UserEndSessionsController, :delete
    delete "/users/log-out", UserSessionController, :delete
  end
end
