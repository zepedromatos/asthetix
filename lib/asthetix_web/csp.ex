defmodule AsthetixWeb.CSP do
  @moduledoc """
  Content-Security-Policy with a per-request script nonce (spec 05 §security).

  The nonce is assigned as `@csp_nonce` for the root layout's inline theme
  script and for third-party dashboards (`csp_nonce_assign_key: :csp_nonce`).
  Styles allow `'unsafe-inline'` because LiveView/topbar set `style` attributes.

  Path prefixes listed in `config :asthetix, AsthetixWeb.CSP, skip_prefixes: [...]`
  get no header (dev-only tooling such as the Swoosh mailbox preview).
  """

  @behaviour Plug

  import Plug.Conn

  @skip_prefixes Application.compile_env(:asthetix, [__MODULE__, :skip_prefixes], [])

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    nonce = 18 |> :crypto.strong_rand_bytes() |> Base.encode64()
    conn = assign(conn, :csp_nonce, nonce)

    if Enum.any?(@skip_prefixes, &String.starts_with?(conn.request_path, &1)) do
      conn
    else
      put_resp_header(conn, "content-security-policy", policy(nonce))
    end
  end

  @doc "The policy string for a given nonce."
  @spec policy(String.t()) :: String.t()
  def policy(nonce) do
    Enum.join(
      [
        "default-src 'self'",
        "script-src 'self' 'nonce-#{nonce}'",
        "style-src 'self' 'unsafe-inline'",
        "img-src 'self' data: blob:",
        "font-src 'self' data:",
        "connect-src 'self'",
        "object-src 'none'",
        "base-uri 'self'",
        "frame-ancestors 'none'",
        "form-action 'self'"
      ],
      "; "
    )
  end
end
