defmodule AsthetixWeb.OpsTest do
  # Not async: toggles application env.
  use AsthetixWeb.ConnCase, async: false

  describe "/healthz" do
    test "answers 200 without a session cookie", %{conn: conn} do
      conn = get(conn, "/healthz")
      assert response(conn, 200) == "ok"
      assert get_resp_header(conn, "set-cookie") == []
    end
  end

  describe "/staging/mailbox" do
    test "404 when not configured", %{conn: conn} do
      assert conn |> get("/staging/mailbox") |> response(404)
    end

    test "requires basic auth when configured", %{conn: conn} do
      Application.put_env(:asthetix, :staging_mailbox,
        username: "staging",
        password: "p" <> String.duplicate("x", 20)
      )

      on_exit(fn -> Application.delete_env(:asthetix, :staging_mailbox) end)

      assert conn |> get("/staging/mailbox") |> response(401)

      authed =
        build_conn()
        |> put_req_header(
          "authorization",
          Plug.BasicAuth.encode_basic_auth("staging", "p" <> String.duplicate("x", 20))
        )
        |> get("/staging/mailbox")

      refute authed.status in [401, 404]
    end
  end
end
