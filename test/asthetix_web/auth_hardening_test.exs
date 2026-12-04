defmodule AsthetixWeb.AuthHardeningTest do
  # Spec 03 §1: compensating controls while two-factor login is deferred.
  use AsthetixWeb.ConnCase, async: true

  import Asthetix.AccountsFixtures
  import Asthetix.DataCase, only: [errors_on: 1]

  alias Asthetix.Accounts
  alias Asthetix.Accounts.User
  alias Asthetix.Repo
  alias AsthetixWeb.LoginThrottle
  alias AsthetixWeb.SessionTimeout

  @new_device_subject "New sign-in to your Asthetix account"
  @lockout_subject "Too many sign-in attempts on your Asthetix account"

  defp password_login(conn, email, password) do
    post(conn, ~p"/users/log-in", %{"user" => %{"email" => email, "password" => password}})
  end

  defp audit_count(action) do
    %{rows: [[n]]} =
      Repo.query!("SELECT count(*)::int FROM audit_events WHERE action = $1", [action])

    n
  end

  describe "password policy" do
    test "rejects passwords from the common-password list" do
      changeset =
        User.password_changeset(%User{}, %{password: "000000000000"}, hash_password: false)

      assert "is too common; choose a less predictable password" in errors_on(changeset).password
    end

    test "accepts an uncommon password" do
      changeset =
        User.password_changeset(%User{}, %{password: "lisbon tram 28 at dawn"},
          hash_password: false
        )

      assert changeset.valid?
    end
  end

  describe "authenticate/2 (second-factor seam)" do
    test "returns the user for valid credentials and an error otherwise" do
      user = user_fixture() |> set_password()
      assert {:ok, %User{id: id}} = Accounts.authenticate(user.email, valid_user_password())
      assert id == user.id
      assert {:error, :invalid_credentials} = Accounts.authenticate(user.email, "wrong password!")
      refute Accounts.second_factor_required?(user)
    end
  end

  describe "new-device alerts" do
    setup do
      %{user: user_fixture() |> set_password()}
    end

    test "first device is not alerted; a second, unknown device is", %{conn: conn, user: user} do
      conn1 = password_login(conn, user.email, valid_user_password())
      assert redirected_to(conn1) =~ "/"
      refute_received {:email, %{subject: @new_device_subject}}

      _conn2 = password_login(build_conn(), user.email, valid_user_password())
      assert_received {:email, %{subject: @new_device_subject, text_body: body}}
      assert body =~ "/users/end-sessions/"
      assert audit_count("login.new_device") >= 1
    end

    test "the same device (cookie) is not alerted again", %{conn: conn, user: user} do
      conn1 = password_login(conn, user.email, valid_user_password())
      # another device first, so the user has more than one device on record
      password_login(build_conn(), user.email, valid_user_password())
      assert_received {:email, %{subject: @new_device_subject}}

      conn1
      |> recycle()
      |> password_login(user.email, valid_user_password())

      refute_received {:email, %{subject: @new_device_subject}}
    end

    test "successful logins are audited", %{conn: conn, user: user} do
      before = audit_count("login.success")
      password_login(conn, user.email, valid_user_password())
      assert audit_count("login.success") == before + 1
    end
  end

  describe "end all sessions" do
    setup do
      user = user_fixture()

      token =
        extract_user_token(fn url ->
          Accounts.deliver_new_device_alert(
            user,
            %{at: DateTime.utc_now(), user_agent: "test"},
            url
          )
        end)

      %{user: user, token: token}
    end

    test "GET only shows a confirmation", %{conn: conn, token: token} do
      conn = get(conn, ~p"/users/end-sessions/#{token}")
      assert html_response(conn, 200) =~ "End all sessions"
    end

    test "POST ends every session and consumes the token", %{conn: conn, user: user, token: token} do
      session_token = Accounts.generate_user_session_token(user)
      conn = log_in_user(conn, user)

      conn = post(conn, ~p"/users/end-sessions/#{token}")
      assert redirected_to(conn) == ~p"/users/log-in"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "All sessions were ended"
      refute Accounts.get_user_by_session_token(session_token)

      conn = post(build_conn(), ~p"/users/end-sessions/#{token}")
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "invalid or has expired"
    end

    test "an invalid token is rejected", %{conn: conn} do
      conn = get(conn, ~p"/users/end-sessions/not-a-token")
      assert redirected_to(conn) == ~p"/users/log-in"
    end
  end

  describe "failed-login lockout" do
    test "locks password login after 10 failures and tells the owner", %{conn: conn} do
      user = user_fixture() |> set_password()

      for _ <- 1..10, do: password_login(conn, user.email, "wrong password!")

      assert_received {:email, %{subject: @lockout_subject}}
      assert audit_count("login.failure") >= 10

      conn = password_login(build_conn(), user.email, valid_user_password())
      assert redirected_to(conn) == ~p"/users/log-in"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "Too many sign-in attempts"
      refute get_session(conn, :user_token)
    end

    test "unknown emails get the same treatment (no enumeration)", %{conn: conn} do
      email = unique_user_email()
      for _ <- 1..10, do: password_login(conn, email, "wrong password!")
      assert LoginThrottle.locked?(email)
      refute_received {:email, %{subject: @lockout_subject}}
    end
  end

  describe "magic-link throttle" do
    test "allows 5 requests per email per window" do
      email = unique_user_email()
      assert Enum.all?(1..5, fn _ -> LoginThrottle.allow_magic_link?(email) end)
      refute LoginThrottle.allow_magic_link?(email)
    end
  end

  describe "session timeouts" do
    setup do
      user = user_fixture()
      %{user: user}
    end

    defp session_conn(user, last_active_at, authenticated_at) do
      build_conn()
      |> init_test_session(%{last_active_at: last_active_at})
      |> fetch_flash()
      |> assign(
        :current_scope,
        Asthetix.Scope.for_user(%{user | authenticated_at: authenticated_at})
      )
    end

    test "an active session is kept and its activity time refreshed", %{user: user} do
      now = System.os_time(:second)
      conn = session_conn(user, now - 60, DateTime.utc_now())
      conn = SessionTimeout.call(conn, idle_minutes: 30, absolute_hours: 12)
      refute conn.halted
      assert get_session(conn, :last_active_at) >= now
    end

    test "an idle session is ended", %{user: user} do
      conn = session_conn(user, System.os_time(:second) - 31 * 60, DateTime.utc_now())
      conn = SessionTimeout.call(conn, idle_minutes: 30, absolute_hours: 12)
      assert conn.halted
      assert redirected_to(conn) == ~p"/users/log-in"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "session expired"
    end

    test "a session past the absolute limit is ended even if active", %{user: user} do
      authenticated_at = DateTime.add(DateTime.utc_now(), -13, :hour)
      conn = session_conn(user, System.os_time(:second), authenticated_at)
      conn = SessionTimeout.call(conn, idle_minutes: 30, absolute_hours: 12)
      assert conn.halted
    end

    test "limits can be disabled", %{user: user} do
      conn = session_conn(user, 0, DateTime.add(DateTime.utc_now(), -1000, :hour))
      refute SessionTimeout.call(conn, idle_minutes: nil, absolute_hours: nil).halted
    end
  end
end
