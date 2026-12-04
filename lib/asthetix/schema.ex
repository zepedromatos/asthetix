defmodule Asthetix.Schema do
  @moduledoc """
  Base for every Ecto schema in Asthetix (spec 02).

  - Primary keys are UUIDv7: time-ordered (good index locality) and not enumerable.
  - Foreign keys are binary IDs.
  - Timestamps are `utc_datetime_usec`.

      use Asthetix.Schema
  """

  defmacro __using__(_opts) do
    quote do
      use Ecto.Schema

      @primary_key {:id, Uniq.UUID, version: 7, autogenerate: true}
      @foreign_key_type :binary_id
      @timestamps_opts [type: :utc_datetime_usec]
    end
  end
end
