defmodule Asthetix.Scope do
  @moduledoc """
  Who is acting, in which context (spec 03 §2). Every public context function
  takes a `%Scope{}` as its first argument, and `Repo.scoped/2` turns it into the
  database session settings that row-level security reads.

  `clinic_ids` and `patient_id` are the only fields RLS sees. Role and care
  relationship rules live in `Asthetix.Policy`.
  """

  @type role :: :patient | :doctor | :receptionist | :manager | :org_admin | :platform_admin
  @type channel :: :ui | :export | :agent | :import

  @type t :: %__MODULE__{
          user: struct() | nil,
          display_name: String.t() | nil,
          context: :patient | {:membership, struct()} | :platform | :system | nil,
          role: role() | nil,
          patient_id: Ecto.UUID.t() | nil,
          doctor_id: Ecto.UUID.t() | nil,
          clinic_ids: [Ecto.UUID.t()],
          organization_id: Ecto.UUID.t() | nil,
          request_id: String.t() | nil,
          ip_hash: String.t() | nil,
          channel: channel()
        }

  defstruct user: nil,
            display_name: nil,
            context: nil,
            role: nil,
            patient_id: nil,
            doctor_id: nil,
            clinic_ids: [],
            organization_id: nil,
            request_id: nil,
            ip_hash: nil,
            channel: :ui

  @doc """
  Scope for an authenticated user, as used by the authentication layer
  (phx.gen.auth). Tenant fields are filled in when a context is chosen (M1).
  Returns `nil` for `nil`.
  """
  @spec for_user(Asthetix.Accounts.User.t() | nil) :: t() | nil
  def for_user(%Asthetix.Accounts.User{} = user), do: %__MODULE__{user: user}
  def for_user(nil), do: nil

  @doc "A scope with no user and no tenant access (e.g. before login). RLS returns no rows."
  @spec anonymous(keyword()) :: t()
  def anonymous(attrs \\ []), do: struct!(__MODULE__, attrs)

  @doc "The acting user's id, if any."
  @spec user_id(t()) :: Ecto.UUID.t() | nil
  def user_id(%__MODULE__{user: %{id: id}}), do: id
  def user_id(%__MODULE__{}), do: nil
end
