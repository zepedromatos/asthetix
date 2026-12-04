defmodule Asthetix.Repo.Migrations.AddErrorTracker do
  use Ecto.Migration

  # Operator data, not tenant data: no RLS. Context is filtered by
  # AsthetixWeb.ErrorFilter before it is stored.
  def up, do: ErrorTracker.Migration.up(version: 5)
  def down, do: ErrorTracker.Migration.down(version: 1)
end
