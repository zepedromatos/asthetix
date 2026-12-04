defmodule Asthetix.Migration do
  @moduledoc """
  Migration helpers for the database-level guarantees in spec 02 §5 and spec 03 §6.

      import Asthetix.Migration

      def change do
        create table(:access_events) do ... end
        insert_only(:access_events)
        enable_rls(:access_events, patient: true)
      end

  The `*_statements` functions return the raw SQL statements (one per element:
  Postgres won't run several commands in one prepared statement), so tests can
  apply exactly the same SQL to throwaway tables.
  """

  import Ecto.Migration, only: [execute: 2, repo: 0]

  @doc "Makes `table` insert-only: UPDATE, DELETE and TRUNCATE raise."
  @spec insert_only(atom() | String.t()) :: :ok
  def insert_only(table) do
    {up, down} = insert_only_statements(table)
    execute(fn -> run_all(up) end, fn -> run_all(down) end)
  end

  @doc """
  Enables and forces row-level security on `table`, restricted to the clinics in
  the `asthetix.clinic_ids` session setting.

  Options:
    * `:patient` – also allow rows whose `patient_id` matches `asthetix.patient_id`
      (patient context, read-only by convention). Default `false`.
    * `:append` – `:scoped` (default) applies the same condition to writes
      (`WITH CHECK`). `:anywhere` lets any session INSERT (but still only read
      in scope); use it only for append-only logs that must never lose an entry,
      such as `audit_events` (spec 02 §7).
  """
  @spec enable_rls(atom() | String.t(), keyword()) :: :ok
  def enable_rls(table, opts \\ []) do
    {up, down} = enable_rls_statements(table, opts)
    execute(fn -> run_all(up) end, fn -> run_all(down) end)
  end

  @doc false
  @spec insert_only_statements(atom() | String.t()) :: {[String.t()], [String.t()]}
  def insert_only_statements(table) do
    t = ident!(table)

    up = [
      "CREATE TRIGGER #{t}_insert_only BEFORE UPDATE OR DELETE ON #{t} " <>
        "FOR EACH ROW EXECUTE FUNCTION asthetix_forbid_mutation()",
      "CREATE TRIGGER #{t}_no_truncate BEFORE TRUNCATE ON #{t} " <>
        "FOR EACH STATEMENT EXECUTE FUNCTION asthetix_forbid_mutation()"
    ]

    down = [
      "DROP TRIGGER IF EXISTS #{t}_no_truncate ON #{t}",
      "DROP TRIGGER IF EXISTS #{t}_insert_only ON #{t}"
    ]

    {up, down}
  end

  @doc false
  @spec enable_rls_statements(atom() | String.t(), keyword()) :: {[String.t()], [String.t()]}
  def enable_rls_statements(table, opts \\ []) do
    t = ident!(table)

    condition =
      if Keyword.get(opts, :patient, false),
        do: "(#{clinic_clause()}) OR (#{patient_clause()})",
        else: clinic_clause()

    policies =
      case Keyword.get(opts, :append, :scoped) do
        :scoped ->
          [
            "CREATE POLICY #{t}_tenant_isolation ON #{t} " <>
              "USING (#{condition}) WITH CHECK (#{condition})"
          ]

        :anywhere ->
          [
            "CREATE POLICY #{t}_tenant_read ON #{t} FOR SELECT USING (#{condition})",
            "CREATE POLICY #{t}_append ON #{t} FOR INSERT WITH CHECK (true)"
          ]
      end

    up =
      [
        "ALTER TABLE #{t} ENABLE ROW LEVEL SECURITY",
        "ALTER TABLE #{t} FORCE ROW LEVEL SECURITY"
      ] ++ policies

    down = [
      "DROP POLICY IF EXISTS #{t}_tenant_isolation ON #{t}",
      "DROP POLICY IF EXISTS #{t}_tenant_read ON #{t}",
      "DROP POLICY IF EXISTS #{t}_append ON #{t}",
      "ALTER TABLE #{t} NO FORCE ROW LEVEL SECURITY",
      "ALTER TABLE #{t} DISABLE ROW LEVEL SECURITY"
    ]

    {up, down}
  end

  defp run_all(statements), do: Enum.each(statements, &repo().query!(&1, [], log: :info))

  # Session settings are set per transaction by Repo.scoped/2 (spec 03 §6).
  # Once a custom setting has been used in a session it reverts to '' (not NULL)
  # after the transaction, hence the NULLIF. No setting => no rows (fail closed).
  defp clinic_clause do
    "clinic_id = ANY (string_to_array(NULLIF(current_setting('asthetix.clinic_ids', true), ''), ',')::uuid[])"
  end

  defp patient_clause do
    "patient_id = NULLIF(current_setting('asthetix.patient_id', true), '')::uuid"
  end

  defp ident!(table) do
    name = to_string(table)

    if Regex.match?(~r/\A[a-z_][a-z0-9_]{0,40}\z/, name) do
      name
    else
      raise ArgumentError, "invalid table name: #{inspect(name)}"
    end
  end
end
