defmodule Asthetix.Repo do
  use Ecto.Repo,
    otp_app: :asthetix,
    adapter: Ecto.Adapters.Postgres

  alias Asthetix.Scope

  @settings_sql "SELECT set_config('asthetix.clinic_ids', $1, true), set_config('asthetix.patient_id', $2, true)"
  @scope_key {__MODULE__, :scope}

  @doc """
  Runs `fun` in a transaction whose row-level security settings come from `scope`
  (spec 03 §6). All tenant data access goes through this.

  Return value:
    * `fun` returns `{:ok, value}` → `{:ok, value}`
    * `fun` returns `{:error, reason}` → transaction rolled back, `{:error, reason}`
    * `fun` returns anything else → `{:ok, value}`

  Settings are bound parameters with `is_local = true`, and are cleared again
  before returning, so they never outlive the call, even inside an outer
  transaction. Nesting is allowed only with an equivalent scope; nesting with a
  different tenant scope raises, because it would switch tenants partway
  through a transaction.
  """
  @spec scoped(Scope.t(), (-> any())) :: {:ok, any()} | {:error, any()}
  def scoped(%Scope{} = scope, fun) when is_function(fun, 0) do
    key = settings_key(scope)

    case Process.get(@scope_key) do
      nil -> run_scoped(key, fun)
      ^key -> fun |> apply([]) |> normalize()
      _other -> raise ArgumentError, "nested Repo.scoped/2 with a different tenant scope"
    end
  end

  defp run_scoped({clinic_ids, patient_id} = key, fun) do
    transaction(fn ->
      query!(@settings_sql, [clinic_ids, patient_id])
      Process.put(@scope_key, key)

      try do
        case fun.() do
          {:ok, value} -> value
          {:error, reason} -> rollback(reason)
          value -> value
        end
      after
        Process.delete(@scope_key)
        clear_settings()
      end
    end)
  end

  # After a failed statement the transaction is aborted and nothing more can run;
  # the rollback undoes the settings anyway.
  defp clear_settings do
    query!(@settings_sql, ["", ""])
  rescue
    Postgrex.Error -> :ok
  end

  defp normalize({:ok, _} = ok), do: ok
  defp normalize({:error, _} = error), do: error
  defp normalize(value), do: {:ok, value}

  defp settings_key(%Scope{clinic_ids: clinic_ids, patient_id: patient_id}) do
    ids = clinic_ids |> Enum.map(&uuid!/1) |> Enum.uniq() |> Enum.sort() |> Enum.join(",")
    {ids, if(patient_id, do: uuid!(patient_id), else: "")}
  end

  defp uuid!(value) do
    case Ecto.UUID.cast(value) do
      {:ok, uuid} -> uuid
      :error -> raise ArgumentError, "invalid UUID in scope: #{inspect(value)}"
    end
  end
end
