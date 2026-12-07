defmodule Asthetix.Repo.Migrations.CreateInsertOnlyGuard do
  use Ecto.Migration

  # Spec 02 §5 rule 1: ledger and audit tables are insert-only.
  # Tables opt in with Asthetix.Migration.insert_only/1.
  def up do
    execute("""
    CREATE OR REPLACE FUNCTION asthetix_forbid_mutation() RETURNS trigger
    LANGUAGE plpgsql AS $$
    BEGIN
      RAISE EXCEPTION 'table % is insert-only (% not allowed)', TG_TABLE_NAME, TG_OP
        USING ERRCODE = 'restrict_violation';
    END;
    $$;
    """)
  end

  def down do
    execute("DROP FUNCTION IF EXISTS asthetix_forbid_mutation()")
  end
end
