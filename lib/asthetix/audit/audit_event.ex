defmodule Asthetix.Audit.AuditEvent do
  @moduledoc """
  A write or administrative action (spec 02 §7): logins, membership changes,
  exports, authorization denials. Insert-only. `metadata` never holds clinical
  payload (enforced in `Asthetix.Audit`).
  """

  use Asthetix.Schema

  import Ecto.Changeset

  @type t :: %__MODULE__{}

  schema "audit_events" do
    field :actor_user_id, :binary_id
    field :action, :string
    field :clinic_id, :binary_id
    field :subject_table, :string
    field :subject_id, :binary_id
    field :metadata, :map, default: %{}
    field :request_id, :string
    field :ip_hash, :string

    timestamps(inserted_at: :at, updated_at: false)
  end

  @doc false
  def changeset(attrs) do
    %__MODULE__{}
    |> cast(attrs, [
      :actor_user_id,
      :action,
      :clinic_id,
      :subject_table,
      :subject_id,
      :metadata,
      :request_id,
      :ip_hash
    ])
    |> validate_required([:action])
    |> validate_format(:action, ~r/\A[a-z][a-z_]*(\.[a-z][a-z_]*)+\z/)
    |> validate_length(:action, max: 64)
  end
end
