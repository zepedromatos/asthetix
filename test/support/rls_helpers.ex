defmodule Asthetix.RLSHelpers do
  @moduledoc """
  Helpers for exercising row-level security and insert-only guarantees in tests.

  Everything runs inside the test's sandbox transaction and is rolled back.
  """

  alias Asthetix.Repo

  @tester "asthetix_rls_tester"

  @doc """
  Creates a throwaway tenant table with the production insert-only and RLS SQL
  applied, and grants it to the unprivileged tester role. Returns the table name.
  """
  @spec create_probe_table!(keyword()) :: String.t()
  def create_probe_table!(opts \\ []) do
    table = "probe_" <> Base.encode16(:crypto.strong_rand_bytes(6), case: :lower)

    Repo.query!("""
    CREATE TABLE #{table} (
      id uuid PRIMARY KEY,
      clinic_id uuid NOT NULL,
      patient_id uuid,
      note text
    )
    """)

    if Keyword.get(opts, :insert_only, true) do
      {sql, _} = Asthetix.Migration.insert_only_sql(table)
      exec_multi!(sql)
    end

    if Keyword.get(opts, :rls, true) do
      {sql, _} =
        Asthetix.Migration.enable_rls_sql(table, patient: Keyword.get(opts, :patient, true))

      exec_multi!(sql)
    end

    Repo.query!("GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE ON #{table} TO #{@tester}")
    table
  end

  @doc "Inserts a row as the connection's own (privileged) role."
  @spec insert_probe!(String.t(), Ecto.UUID.t(), Ecto.UUID.t() | nil, String.t()) :: Ecto.UUID.t()
  def insert_probe!(table, clinic_id, patient_id \\ nil, note \\ "row") do
    id = Ecto.UUID.generate()

    Repo.query!(
      "INSERT INTO #{table} (id, clinic_id, patient_id, note) VALUES ($1, $2, $3, $4)",
      [dump(id), dump(clinic_id), dump(patient_id), note]
    )

    id
  end

  @doc """
  Runs `fun` as the unprivileged tester role with the given session settings,
  exactly as `Repo.scoped/2` would set them. Role and settings are reset afterwards.

  Options: `clinic_ids` (list of UUIDs), `patient_id` (UUID or nil).
  """
  @spec as_tester(keyword(), (-> result)) :: result when result: var
  def as_tester(settings, fun) do
    clinic_ids = settings |> Keyword.get(:clinic_ids, []) |> Enum.join(",")
    patient_id = Keyword.get(settings, :patient_id) || ""

    Repo.query!("SET LOCAL ROLE #{@tester}")

    Repo.query!(
      "SELECT set_config('asthetix.clinic_ids', $1, true), set_config('asthetix.patient_id', $2, true)",
      [clinic_ids, patient_id]
    )

    try do
      fun.()
    after
      Repo.query!("RESET ROLE")

      Repo.query!(
        "SELECT set_config('asthetix.clinic_ids', '', true), set_config('asthetix.patient_id', '', true)"
      )
    end
  end

  @doc "Runs a statement inside a savepoint so an expected error doesn't abort the test transaction."
  @spec in_savepoint((-> any())) :: {:ok, any()} | {:error, Exception.t()}
  def in_savepoint(fun) do
    Repo.transaction(fn -> fun.() end)
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc "Postgres SQLSTATE name of a Postgrex error."
  @spec pg_code(Postgrex.Error.t()) :: atom() | nil
  def pg_code(%Postgrex.Error{postgres: %{code: code}}), do: code
  def pg_code(_), do: nil

  defp exec_multi!(sql) do
    sql
    |> String.split(~r/;\s*\n/, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.each(&Repo.query!/1)
  end

  defp dump(nil), do: nil
  defp dump(uuid), do: Ecto.UUID.dump!(uuid)
end
