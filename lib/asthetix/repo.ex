defmodule Asthetix.Repo do
  use Ecto.Repo,
    otp_app: :asthetix,
    adapter: Ecto.Adapters.Postgres
end
