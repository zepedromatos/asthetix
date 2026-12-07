defmodule Asthetix.RateLimit do
  @moduledoc """
  In-memory rate limiter (Hammer, ETS backend). Single-node is fine for the
  pilot; a Postgres-backed backend is the upgrade path if we run several nodes.
  """

  use Hammer, backend: :ets
end
