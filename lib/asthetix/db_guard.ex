defmodule Asthetix.DbGuard do
  @moduledoc """
  Refuses to boot when the app's database role could bypass row-level security
  (spec 03 §6). Superusers and roles with BYPASSRLS ignore RLS policies, even
  forced ones, so tenant isolation at the database level would silently vanish.

  Enabled with `config :asthetix, :db_guard, true` (prod). Dev and test usually
  connect as a superuser and rely on `SET LOCAL ROLE` in the RLS tests instead.
  """

  alias Asthetix.Repo

  @spec verify() :: :ok | {:error, String.t()}
  def verify do
    if Application.get_env(:asthetix, :db_guard, false), do: check(), else: :ok
  end

  @spec check() :: :ok | {:error, String.t()}
  def check do
    %{rows: [[role, superuser?, bypass?]]} =
      Repo.query!(
        "SELECT current_user::text, rolsuper, rolbypassrls FROM pg_roles WHERE rolname = current_user"
      )

    cond do
      superuser? ->
        {:error, "database role #{role} is a superuser; row-level security would be bypassed"}

      bypass? ->
        {:error, "database role #{role} has BYPASSRLS; row-level security would be bypassed"}

      true ->
        :ok
    end
  end
end
