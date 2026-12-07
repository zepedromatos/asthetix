defmodule AsthetixWeb.CSPTest do
  use AsthetixWeb.ConnCase, async: true

  test "HTML responses carry a nonce-based CSP matching the inline script", %{conn: conn} do
    conn = get(conn, ~p"/")
    [csp] = get_resp_header(conn, "content-security-policy")

    assert csp =~ "default-src 'self'"
    assert csp =~ "frame-ancestors 'none'"
    assert csp =~ "object-src 'none'"
    refute csp =~ "script-src 'self' 'unsafe-inline'"

    [_, nonce] = Regex.run(~r/'nonce-([^']+)'/, csp)
    assert nonce == conn.assigns.csp_nonce
    assert html_response(conn, 200) =~ ~s(<script nonce="#{nonce}">)
  end

  test "nonce differs per request", %{conn: conn} do
    n1 = get(conn, ~p"/").assigns.csp_nonce
    n2 = get(build_conn(), ~p"/").assigns.csp_nonce
    refute n1 == n2
  end
end
