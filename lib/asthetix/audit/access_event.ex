defmodule Asthetix.Audit.AccessEvent do
  @moduledoc """
  A read of clinical data (spec 02 §7). Insert-only. Shown to the patient in
  "Who accessed my record" (Lei 58/2019 art. 29(6)).
  """

  use Asthetix.Schema

  import Ecto.Changeset

  @type t :: %__MODULE__{}

  @actions [:view_record, :view_photo, :search_result, :export, :agent_tool]
  @channels [:ui, :export, :agent, :import]

  schema "access_events" do
    field :actor_user_id, :binary_id
    field :actor_role, :string
    field :actor_display_name, :string
    field :clinic_id, :binary_id
    field :patient_id, :binary_id
    field :clinic_patient_id, :binary_id
    field :action, Ecto.Enum, values: @actions
    field :resource_table, :string
    field :resource_id, :binary_id
    field :channel, Ecto.Enum, values: @channels
    field :request_id, :string
    field :ip_hash, :string

    timestamps(inserted_at: :at, updated_at: false)
  end

  @doc false
  def actions, do: @actions

  @doc false
  def changeset(attrs) do
    %__MODULE__{}
    |> cast(attrs, [
      :actor_user_id,
      :actor_role,
      :actor_display_name,
      :clinic_id,
      :patient_id,
      :clinic_patient_id,
      :action,
      :resource_table,
      :resource_id,
      :channel,
      :request_id,
      :ip_hash
    ])
    |> validate_required([:action, :resource_table, :channel])
    |> validate_length(:resource_table, max: 64)
    |> validate_target()
  end

  # An access event that names neither a clinic nor a patient can't be shown to
  # anyone (RLS) and can't satisfy art. 29(6), so it is rejected.
  defp validate_target(changeset) do
    if get_field(changeset, :clinic_id) || get_field(changeset, :patient_id) do
      changeset
    else
      add_error(changeset, :clinic_id, "clinic_id or patient_id is required")
    end
  end
end
