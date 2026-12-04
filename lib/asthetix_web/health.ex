defmodule AsthetixWeb.Health do
  @moduledoc """
  `GET /healthz` → `200 ok`, answered before sessions, logging params or the
  router. Excluded from `force_ssl` so the platform probe can use plain HTTP.
  Liveness only: the DB is checked at boot by `Asthetix.DbGuard`.
  """

  @behaviour Plug

  import Plug.Conn

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{method: "GET", request_path: "/healthz"} = conn, _opts) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(200, "ok")
    |> halt()
  end

  def call(conn, _opts), do: conn
end
