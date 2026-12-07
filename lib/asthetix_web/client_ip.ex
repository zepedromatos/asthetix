defmodule AsthetixWeb.ClientIP do
  @moduledoc """
  Keyed hash of the client IP for audit and rate limiting: lets us correlate
  requests without storing raw IP addresses (data minimisation).
  """

  @spec hash(Plug.Conn.t()) :: String.t()
  def hash(%Plug.Conn{remote_ip: ip}) do
    secret = AsthetixWeb.Endpoint.config(:secret_key_base)

    :hmac
    |> :crypto.mac(:sha256, secret, ip |> :inet.ntoa() |> to_string())
    |> Base.encode16(case: :lower)
    |> binary_part(0, 32)
  end
end
