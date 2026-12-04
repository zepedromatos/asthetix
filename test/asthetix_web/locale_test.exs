defmodule AsthetixWeb.LocaleTest do
  use AsthetixWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Asthetix.AccountsFixtures

  alias Asthetix.Accounts
  alias Asthetix.Accounts.UserNotifier
  alias AsthetixWeb.CoreComponents
  alias AsthetixWeb.Locale

  describe "plug" do
    test "defaults to the configured locale (en in tests)", %{conn: conn} do
      conn = get(conn, ~p"/")
      assert conn.assigns.locale == "en"
      assert html_response(conn, 200) =~ ~s( lang="en">)
    end

    test "Accept-Language pt picks pt_PT", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept-language", "pt-PT,pt;q=0.9,en;q=0.8")
        |> get(~p"/users/log-in")

      html = html_response(conn, 200)
      assert html =~ ~s( lang="pt-PT">)
      assert html =~ "Iniciar sessão"
      assert html =~ "Entrar com email"
      assert get_session(conn, :locale) == "pt_PT"
    end

    test "?locale= overrides the header and is remembered", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept-language", "pt-PT")
        |> get(~p"/?locale=en")

      assert get_session(conn, :locale) == "en"

      conn = conn |> recycle() |> put_req_header("accept-language", "pt-PT") |> get(~p"/")
      assert conn.assigns.locale == "en"
    end

    test "unknown locales are ignored", %{conn: conn} do
      conn = get(conn, ~p"/?locale=xx")
      assert conn.assigns.locale == "en"
    end

    test "locale survives login (session renewal)", %{conn: conn} do
      user = user_fixture()

      token =
        extract_user_token(fn url -> Accounts.deliver_login_instructions(user, url) end)

      conn =
        conn
        |> init_test_session(locale: "pt_PT")
        |> post(~p"/users/log-in", %{"user" => %{"token" => token}})

      assert redirected_to(conn) == ~p"/"
      assert get_session(conn, :locale) == "pt_PT"
    end
  end

  describe "LiveView" do
    test "renders in the session locale", %{conn: conn} do
      {:ok, _lv, html} = conn |> init_test_session(locale: "pt_PT") |> live(~p"/users/log-in")
      assert html =~ "Iniciar sessão"
      assert html =~ "Palavra-passe"
    end
  end

  describe "Accept-Language parsing" do
    test "maps language ranges" do
      assert Locale.from_accept_language(["pt-BR,en;q=0.5"]) == "pt_PT"
      assert Locale.from_accept_language(["fr-FR, en-GB;q=0.7"]) == "en"
      assert Locale.from_accept_language(["de"]) == nil
      assert Locale.from_accept_language([]) == nil
    end
  end

  describe "translations" do
    test "changeset errors are translated" do
      Gettext.put_locale(AsthetixWeb.Gettext, "pt_PT")

      assert CoreComponents.translate_error({"can't be blank", []}) ==
               "não pode estar vazio"

      assert CoreComponents.translate_error(
               {"should be at least %{count} character(s)", [count: 12]}
             ) == "deve ter pelo menos 12 caracteres"
    end

    test "account emails follow the process locale" do
      user = unconfirmed_user_fixture()
      Gettext.put_locale(AsthetixWeb.Gettext, "pt_PT")

      {:ok, email} =
        UserNotifier.deliver_login_instructions(user, "https://x/[TOKEN]")

      assert email.subject == "Instruções de confirmação"
      assert email.text_body =~ "Pode confirmar a sua conta"
    end
  end
end
