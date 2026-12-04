defmodule AsthetixWeb.PlatformAdmin do
  @moduledoc """
  Guards operator-only tooling (the error dashboard at `/platform/errors`).

  Until platform roles arrive (M1), platform admins are an email allowlist
  from `config :asthetix, :platform_admin_emails` (env `PLATFORM_ADMIN_EMAILS`
  in prod). The user must be logged in with a confirmed email. Everyone else
  gets a 404, and the denial is audited as `authz.denied`.
  """

  @behaviour Plug

  import Plug.Conn

  alias Asthetix.Audit
  alias Asthetix.Scope

  @doc "True if the scope's user is a confirmed platform admin."
  @spec admin?(Scope.t() | nil) :: boolean()
  def admin?(%Scope{user: %{email: email, confirmed_at: %DateTime{}}}) do
    email = String.downcase(email)
    Enum.any?(emails(), &(String.downcase(&1) == email))
  end

  def admin?(_), do: false

  defp emails, do: Application.get_env(:asthetix, :platform_admin_emails, [])

  ## Plug

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    scope = conn.assigns[:current_scope]

    if admin?(scope) do
      conn
    else
      deny(scope, conn.request_path)

      conn
      |> put_status(:not_found)
      |> Phoenix.Controller.put_view(html: AsthetixWeb.ErrorHTML)
      |> Phoenix.Controller.render(:"404")
      |> halt()
    end
  end

  ## LiveView

  @doc false
  def on_mount(:require_platform_admin, _params, _session, socket) do
    scope = socket.assigns[:current_scope]

    if admin?(scope) do
      {:cont, socket}
    else
      deny(scope, "live")
      {:halt, Phoenix.LiveView.redirect(socket, to: "/")}
    end
  end

  defp deny(scope, where) do
    Audit.record_event(scope, "authz.denied", nil, %{
      "resource" => "platform_admin",
      "where" => where
    })
  end
end
