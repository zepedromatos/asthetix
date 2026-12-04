defmodule Asthetix.Repo.Migrations.CreateAuditTables do
  use Ecto.Migration

  import Asthetix.Migration

  # Spec 02 §7. FKs to users/clinics/patients are added in M1, once those tables exist.
  def change do
    create table(:access_events) do
      add :actor_user_id, :binary_id
      add :actor_role, :string, size: 32
      add :actor_display_name, :string
      add :clinic_id, :binary_id
      add :patient_id, :binary_id
      add :clinic_patient_id, :binary_id
      add :action, :string, size: 32, null: false
      add :resource_table, :string, size: 64, null: false
      add :resource_id, :binary_id
      add :channel, :string, size: 16, null: false
      add :request_id, :string
      add :ip_hash, :string

      timestamps(inserted_at: :at, updated_at: false)
    end

    create constraint(:access_events, :access_events_target,
             check: "clinic_id IS NOT NULL OR patient_id IS NOT NULL"
           )

    create index(:access_events, [:patient_id, :at])
    create index(:access_events, [:clinic_id, :at])

    insert_only(:access_events)
    enable_rls(:access_events, patient: true)

    create table(:audit_events) do
      add :actor_user_id, :binary_id
      add :action, :string, size: 64, null: false
      add :clinic_id, :binary_id
      add :subject_table, :string, size: 64
      add :subject_id, :binary_id
      add :metadata, :map, null: false, default: %{}
      add :request_id, :string
      add :ip_hash, :string

      timestamps(inserted_at: :at, updated_at: false)
    end

    create index(:audit_events, [:clinic_id, :at])
    create index(:audit_events, [:actor_user_id, :at])
    create index(:audit_events, [:action, :at])

    insert_only(:audit_events)
    # Logins and other pre-scope events must always be recorded; reads stay scoped.
    enable_rls(:audit_events, append: :anywhere)
  end
end
