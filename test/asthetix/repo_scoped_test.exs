defmodule Asthetix.RepoScopedTest do
  # Spec 03 §6: Repo.scoped/2 is the only way tenant settings reach the database.
  use Asthetix.DataCase, async: true

  import Asthetix.RLSHelpers

  alias Asthetix.Scope

  defp settings do
    %{rows: [[clinics, patient]]} =
      Repo.query!(
        "SELECT current_setting('asthetix.clinic_ids', true), current_setting('asthetix.patient_id', true)"
      )

    {clinics || "", patient || ""}
  end

  defp notes(table) do
    %{rows: rows} = Repo.query!("SELECT note FROM #{table} ORDER BY note")
    List.flatten(rows)
  end

  test "sets clinic and patient settings for the duration of the call" do
    [a, b] = Enum.sort([Ecto.UUID.generate(), Ecto.UUID.generate()])
    patient = Ecto.UUID.generate()

    assert {:ok, {clinics, ^patient}} =
             Repo.scoped(%Scope{clinic_ids: [b, a, a], patient_id: patient}, fn -> settings() end)

    assert clinics == "#{a},#{b}"
  end

  test "settings are cleared afterwards, even inside an outer transaction" do
    Repo.scoped(%Scope{clinic_ids: [Ecto.UUID.generate()]}, fn -> :ok end)
    assert settings() == {"", ""}
  end

  test "settings are cleared when the function raises" do
    assert_raise RuntimeError, fn ->
      Repo.scoped(%Scope{clinic_ids: [Ecto.UUID.generate()]}, fn -> raise "boom" end)
    end

    assert settings() == {"", ""}
  end

  test "unwraps {:ok, _}, passes plain values, rolls back on {:error, _}" do
    table = create_probe_table!(rls: false, insert_only: false)
    clinic = Ecto.UUID.generate()
    scope = %Scope{clinic_ids: [clinic]}

    assert {:ok, 1} = Repo.scoped(scope, fn -> {:ok, 1} end)
    assert {:ok, :plain} = Repo.scoped(scope, fn -> :plain end)

    assert {:error, :nope} =
             Repo.scoped(scope, fn ->
               insert_probe!(table, clinic)
               {:error, :nope}
             end)

    assert notes(table) == []
  end

  test "row-level security follows the scope (unprivileged role)" do
    table = create_probe_table!(insert_only: false)
    [a, b] = [Ecto.UUID.generate(), Ecto.UUID.generate()]
    insert_probe!(table, a, nil, "a")
    insert_probe!(table, b, nil, "b")

    as_tester([], fn ->
      assert {:ok, ["a"]} = Repo.scoped(%Scope{clinic_ids: [a]}, fn -> notes(table) end)
      assert {:ok, ["a", "b"]} = Repo.scoped(%Scope{clinic_ids: [a, b]}, fn -> notes(table) end)
      assert {:ok, []} = Repo.scoped(%Scope{}, fn -> notes(table) end)
      # Outside any scope: fail closed.
      assert notes(table) == []
    end)
  end

  test "nesting with the same scope is allowed" do
    scope = %Scope{clinic_ids: [Ecto.UUID.generate()]}

    # The inner call returns {:ok, :inner}; the outer call unwraps it.
    assert {:ok, :inner} =
             Repo.scoped(scope, fn -> Repo.scoped(scope, fn -> :inner end) end)
  end

  test "nesting with a different tenant scope raises" do
    outer = %Scope{clinic_ids: [Ecto.UUID.generate()]}
    inner = %Scope{clinic_ids: [Ecto.UUID.generate()]}

    assert_raise ArgumentError, ~r/different tenant scope/, fn ->
      Repo.scoped(outer, fn -> Repo.scoped(inner, fn -> :never end) end)
    end
  end

  test "rejects values that aren't UUIDs" do
    assert_raise ArgumentError, ~r/invalid UUID/, fn ->
      Repo.scoped(%Scope{clinic_ids: ["1,2"]}, fn -> :never end)
    end
  end
end
