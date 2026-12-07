defmodule AsthetixWeb.StagingMailbox do
  @moduledoc """
  Guards `/staging/mailbox`: 404 unless `config :asthetix, :staging_mailbox`
  is set (only when `STAGING_MAILBOX_PASSWORD` is present at boot), then HTTP
  basic auth. Staging holds synthetic data only (spec 01 §3).
  """

  @behaviour Plug

  import Plug.Conn

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    case Application.get_env(:asthetix, :staging_mailbox) do
      [username: username, password: password] ->
        Plug.BasicAuth.basic_auth(conn, username: username, password: password)

      _ ->
        conn |> send_resp(404, "Not Found") |> halt()
    end
  end
end
