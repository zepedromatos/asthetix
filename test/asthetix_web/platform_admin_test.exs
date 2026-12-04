defmodule AsthetixWeb.PlatformAdminTest do
  use AsthetixWeb.ConnCase, async: true

  import Asthetix.AccountsFixtures
  import Ecto.Query

  alias Asthetix.Accounts.User
  alias Asthetix.Audit.AuditEvent
  alias Asthetix.Repo
  alias Asthetix.Scope
  alias AsthetixWeb.PlatformAdmin

  # config/test.exs: platform_admin_emails: ["ops@example.com"]

  test "anonymous users are sent to log in", %{conn: conn} do
    conn = get(conn, "/platform/errors")
    assert redirected_to(conn) == ~p"/users/log-in"
  end

  test "non-admins get 404 and the denial is audited", %{conn: conn} do
    user = user_fixture()
    conn = conn |> log_in_user(user) |> get("/platform/errors")
    assert html_response(conn, 404)

    assert Repo.exists?(
             from e in AuditEvent,
               where: e.action == "authz.denied" and e.actor_user_id == ^user.id
           )
  end

  test "platform admins can open the error dashboard", %{conn: conn} do
    admin = user_fixture(%{email: "ops@example.com"})
    conn = conn |> log_in_user(admin) |> get("/platform/errors")
    assert html_response(conn, 200)
  end

  test "unconfirmed admin emails are not admins" do
    refute PlatformAdmin.admin?(%Scope{
             user: %User{email: "ops@example.com", confirmed_at: nil}
           })
  end
end
