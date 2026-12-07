defmodule AsthetixWeb.UserEndSessionsController do
  @moduledoc """
  "End all sessions" link from the new-sign-in alert (spec 03 §1).
  GET only shows a confirmation, so email link scanners can't trigger it;
  the POST ends every session and consumes the token.
  """

  use AsthetixWeb, :controller

  alias Asthetix.Accounts
  alias Asthetix.Audit
  alias Asthetix.Scope
  alias AsthetixWeb.ClientIP
  alias AsthetixWeb.UserAuth

  def show(conn, %{"token" => token}) do
    if Accounts.get_user_by_end_sessions_token(token) do
      render(conn, :show, token: token)
    else
      invalid(conn)
    end
  end

  def delete(conn, %{"token" => token}) do
    case Accounts.end_all_sessions(token) do
      {:ok, {user, sessions}} ->
        UserAuth.disconnect_sessions(sessions)

        {:ok, _} =
          Audit.record_event(Scope.for_user(user), "sessions.end_all", {"users", user.id}, %{},
            ip_hash: ClientIP.hash(conn)
          )

        conn
        |> configure_session(renew: true)
        |> clear_session()
        |> put_flash(
          :info,
          gettext("All sessions were ended. Log in again and change your password.")
        )
        |> redirect(to: ~p"/users/log-in")

      {:error, :invalid_token} ->
        invalid(conn)
    end
  end

  defp invalid(conn) do
    conn
    |> put_flash(:error, gettext("This link is invalid or has expired."))
    |> redirect(to: ~p"/users/log-in")
  end
end
