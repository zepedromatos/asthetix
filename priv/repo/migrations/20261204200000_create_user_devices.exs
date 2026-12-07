defmodule Asthetix.Repo.Migrations.CreateUserDevices do
  use Ecto.Migration

  def change do
    create table(:user_devices) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :device_hash, :string, size: 64, null: false
      add :user_agent, :string, size: 255
      add :first_seen_at, :utc_datetime_usec, null: false
      add :last_seen_at, :utc_datetime_usec, null: false
    end

    create unique_index(:user_devices, [:user_id, :device_hash])
  end
end
