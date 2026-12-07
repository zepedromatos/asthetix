defmodule Asthetix.Audit do
  @moduledoc """
  Access and audit logging (spec 02 §7, spec 05 R3).

  Both functions insert in the caller's current transaction, so an audit row is
  committed if and only if the action it describes is.
  """

  alias Asthetix.Audit.{AccessEvent, AuditEvent}
  alias Asthetix.Repo
  alias Asthetix.Scope

  # Keys that would indicate clinical payload leaking into audit metadata.
  @clinical_keys ~w(
    note notes body batch batch_number lot product product_id procedure procedure_type
    body_area area technique quantity dose units diagnosis treatment photo photos
    clinical internal_note patient_note
  )

  @type resource :: struct() | {String.t() | atom(), Ecto.UUID.t()}

  @doc """
  Records a read of clinical data.

  `resource` is an Ecto struct or a `{table, id}` tuple. `clinic_id`, `patient_id`
  and `clinic_patient_id` are taken from the resource's fields when present and
  can be overridden in `opts`.
  """
  @spec record_access(Scope.t(), atom(), resource(), keyword()) ::
          {:ok, AccessEvent.t()} | {:error, Ecto.Changeset.t()}
  def record_access(%Scope{} = scope, action, resource, opts \\ []) do
    {table, id, fields} = describe(resource)

    %{
      actor_user_id: Scope.user_id(scope),
      actor_role: scope.role && Atom.to_string(scope.role),
      actor_display_name: scope.display_name,
      action: action,
      resource_table: table,
      resource_id: id,
      channel: scope.channel,
      request_id: scope.request_id,
      ip_hash: scope.ip_hash,
      clinic_id: Keyword.get(opts, :clinic_id, fields[:clinic_id]),
      patient_id: Keyword.get(opts, :patient_id, fields[:patient_id]),
      clinic_patient_id: Keyword.get(opts, :clinic_patient_id, fields[:clinic_patient_id])
    }
    |> AccessEvent.changeset()
    |> Repo.insert()
  end

  @doc """
  Records a write or administrative action. `scope` may be `nil` for events that
  happen before a scope exists (e.g. a failed login).

  Raises `ArgumentError` if `metadata` contains clinical keys.
  """
  @spec record_event(Scope.t() | nil, String.t(), resource() | nil, map(), keyword()) ::
          {:ok, AuditEvent.t()} | {:error, Ecto.Changeset.t()}
  def record_event(scope, action, subject, metadata \\ %{}, opts \\ []) do
    ensure_no_clinical_payload!(metadata)
    {table, id, _} = if subject, do: describe(subject), else: {nil, nil, %{}}

    %{
      actor_user_id: scope && Scope.user_id(scope),
      action: action,
      clinic_id: Keyword.get(opts, :clinic_id),
      subject_table: table,
      subject_id: id,
      metadata: metadata,
      request_id: scope && scope.request_id,
      ip_hash: (scope && scope.ip_hash) || Keyword.get(opts, :ip_hash)
    }
    |> AuditEvent.changeset()
    |> Repo.insert()
  end

  @doc false
  @spec ensure_no_clinical_payload!(map()) :: :ok
  def ensure_no_clinical_payload!(metadata) when is_map(metadata) do
    case find_clinical_key(metadata) do
      nil -> :ok
      key -> raise ArgumentError, "audit metadata must not contain clinical data (key: #{key})"
    end
  end

  defp find_clinical_key(map) when is_map(map) do
    Enum.find_value(map, fn {k, v} ->
      key = k |> to_string() |> String.downcase()
      if key in @clinical_keys, do: key, else: find_clinical_key(v)
    end)
  end

  defp find_clinical_key(list) when is_list(list), do: Enum.find_value(list, &find_clinical_key/1)
  defp find_clinical_key(_), do: nil

  defp describe({table, id}), do: {to_string(table), id, %{}}

  defp describe(%{__meta__: %Ecto.Schema.Metadata{source: source}, id: id} = struct) do
    {source, id, Map.take(Map.from_struct(struct), [:clinic_id, :patient_id, :clinic_patient_id])}
  end
end
