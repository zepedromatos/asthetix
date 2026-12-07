defmodule AsthetixWeb.PageControllerTest do
  use AsthetixWeb.ConnCase

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "Your aesthetic treatments, recorded and traceable."
  end
end
