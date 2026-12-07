defmodule Asthetix.DbGuaranteesTest do
  # Spec 02 §5 (insert-only) and spec 03 §6 (RLS, fail closed).
  use Asthetix.DataCase, async: true

  import Asthetix.RLSHelpers

  describe "insert_only" do
    setup do
      %{table: create_probe_table!(rls: false)}
    end

    test "allows INSERT", %{table: table} do
      insert_probe!(table, Ecto.UUID.generate())
      assert %{rows: [[1]]} = Repo.query!("SELECT count(*)::int FROM #{table}")
    end

    test "rejects UPDATE, even for a privileged role", %{table: table} do
      insert_probe!(table, Ecto.UUID.generate())

      assert {:error, error} =
               in_savepoint(fn -> Repo.query!("UPDATE #{table} SET note = 'x'") end)

      assert pg_code(error) == :restrict_violation
      assert error.postgres.message =~ "insert-only"
    end

    test "rejects DELETE", %{table: table} do
      insert_probe!(table, Ecto.UUID.generate())

      assert {:error, error} = in_savepoint(fn -> Repo.query!("DELETE FROM #{table}") end)
      assert pg_code(error) == :restrict_violation
    end

    test "rejects TRUNCATE", %{table: table} do
      assert {:error, error} = in_savepoint(fn -> Repo.query!("TRUNCATE #{table}") end)
      assert pg_code(error) == :restrict_violation
    end
  end

  describe "row-level security" do
    setup do
      table = create_probe_table!(insert_only: false)
      clinic_a = Ecto.UUID.generate()
      clinic_b = Ecto.UUID.generate()
      patient = Ecto.UUID.generate()

      insert_probe!(table, clinic_a, patient, "a1")
      insert_probe!(table, clinic_a, nil, "a2")
      insert_probe!(table, clinic_b, patient, "b1")

      %{table: table, a: clinic_a, b: clinic_b, patient: patient}
    end

    defp notes(table) do
      %{rows: rows} = Repo.query!("SELECT note FROM #{table} ORDER BY note")
      List.flatten(rows)
    end

    test "fails closed: no settings means no rows", %{table: table} do
      assert as_tester([], fn -> notes(table) end) == []
    end

    test "sees only the clinics in scope", %{table: table, a: a, b: b} do
      assert as_tester([clinic_ids: [a]], fn -> notes(table) end) == ["a1", "a2"]
      assert as_tester([clinic_ids: [b]], fn -> notes(table) end) == ["b1"]
      assert as_tester([clinic_ids: [a, b]], fn -> notes(table) end) == ["a1", "a2", "b1"]
    end

    test "an unknown clinic sees nothing", %{table: table} do
      assert as_tester([clinic_ids: [Ecto.UUID.generate()]], fn -> notes(table) end) == []
    end

    test "patient context sees own rows across clinics only", %{table: table, patient: p} do
      assert as_tester([patient_id: p], fn -> notes(table) end) == ["a1", "b1"]
    end

    test "cannot insert into a clinic outside scope", %{table: table, a: a, b: b} do
      result =
        as_tester([clinic_ids: [a]], fn ->
          in_savepoint(fn -> insert_probe!(table, b) end)
        end)

      assert {:error, error} = result
      assert pg_code(error) == :insufficient_privilege
    end

    test "cannot update rows outside scope", %{table: table, a: a} do
      {:ok, %{num_rows: n}} =
        as_tester([clinic_ids: [a]], fn ->
          in_savepoint(fn -> Repo.query!("UPDATE #{table} SET note = 'x'") end)
        end)

      # Only clinic A's two rows were visible to update; clinic B's row is untouched.
      assert n == 2
      assert "b1" in notes(table)
    end

    test "settings don't leak once reset", %{table: table, a: a} do
      as_tester([clinic_ids: [a]], fn -> notes(table) end)
      assert as_tester([], fn -> notes(table) end) == []
    end
  end

  describe "schema-wide invariants" do
    test "every table with a clinic_id column has RLS enabled and forced" do
      %{rows: rows} =
        Repo.query!("""
        SELECT c.relname, c.relrowsecurity, c.relforcerowsecurity
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        JOIN pg_attribute a ON a.attrelid = c.oid AND a.attname = 'clinic_id' AND NOT a.attisdropped
        WHERE n.nspname = 'public' AND c.relkind = 'r' AND c.relname NOT LIKE 'probe\\_%'
        """)

      missing = for [name, enabled, forced] <- rows, not (enabled and forced), do: name
      assert missing == [], "tables without enabled+forced RLS: #{inspect(missing)}"
    end
  end

  describe "Asthetix.Migration" do
    test "emits one SQL command per statement (prepared statements can't hold several)" do
      {up, down} = Asthetix.Migration.enable_rls_statements(:t, append: :anywhere)
      {up2, down2} = Asthetix.Migration.insert_only_statements(:t)

      for stmt <- up ++ down ++ up2 ++ down2 do
        refute String.contains?(stmt, ";"), "multiple commands in: #{stmt}"
      end
    end

    test "rejects unsafe table names" do
      assert_raise ArgumentError, fn ->
        Asthetix.Migration.insert_only_statements("x; DROP TABLE y")
      end

      assert_raise ArgumentError, fn -> Asthetix.Migration.enable_rls_statements("Bad-Name") end
    end
  end

  describe "Asthetix.DbGuard" do
    test "refuses a superuser connection" do
      assert {:error, message} = Asthetix.DbGuard.check()
      assert message =~ "superuser"
    end

    test "accepts a role without SUPERUSER or BYPASSRLS" do
      assert as_tester([], fn -> Asthetix.DbGuard.check() end) == :ok
    end
  end
end
