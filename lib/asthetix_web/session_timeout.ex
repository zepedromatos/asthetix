defmodule AsthetixWeb.SessionTimeout do
  @moduledoc """
  Idle and absolute session timeouts (spec 03 §1).

    * idle: no request for `idle_minutes` → logged out;
    * absolute: `absolute_hours` since the user last actually authenticated
      (password or magic link) → logged out, even if active or remembered.

  Defaults come from `config :asthetix, :session_timeout`; `nil` disables a
  limit. Per-role values arrive with memberships in M1.

  Known gap (M0): an already-open LiveView isn't disconnected when it goes idle;
  the next HTTP request or LiveView mount enforces the limit.
  """

  use Gettext, backend: AsthetixWeb.Gettext

  import Plug.Conn
  import Phoenix.Controller, only: [put_flash: 3]

  alias Asthetix.Scope
  alias AsthetixWeb.UserAuth

  @behaviour Plug

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, opts) do
    config = Application.get_env(:asthetix, :session_timeout, [])
    idle = Keyword.get(opts, :idle_minutes, config[:idle_minutes])
    absolute = Keyword.get(opts, :absolute_hours, config[:absolute_hours])
    now = System.os_time(:second)

    case conn.assigns[:current_scope] do
      %Scope{user: %{authenticated_at: authenticated_at}} ->
        if idle_expired?(get_session(conn, :last_active_at), now, idle) or
             absolute_expired?(authenticated_at, now, absolute) do
          conn
          |> put_flash(:info, gettext("Your session expired. Please log in again."))
          |> UserAuth.expire_session()
        else
          put_session(conn, :last_active_at, now)
        end

      _ ->
        conn
    end
  end

  defp idle_expired?(nil, _now, _minutes), do: false
  defp idle_expired?(_last, _now, nil), do: false
  defp idle_expired?(last, now, minutes), do: now - last > minutes * 60

  defp absolute_expired?(nil, _now, _hours), do: false
  defp absolute_expired?(_at, _now, nil), do: false

  defp absolute_expired?(%DateTime{} = at, now, hours),
    do: now - DateTime.to_unix(at) > hours * 3600
end
