defmodule Asthetix.SchemaTest do
  use ExUnit.Case, async: true

  defmodule Example do
    use Asthetix.Schema

    embedded_schema do
      field :name, :string
      timestamps()
    end
  end

  test "primary keys are UUIDv7" do
    assert {:parameterized, {Uniq.UUID, %{version: 7}}} = Example.__schema__(:type, :id)
  end

  test "timestamps are microsecond UTC" do
    assert Example.__schema__(:type, :inserted_at) == :utc_datetime_usec
  end
end
