defmodule Asthetix.Accounts.UserDevice do
  @moduledoc """
  A browser/device a user has signed in from (spec 02 §2, spec 03 §1).
  Identified by a hash of a random ID kept in a long-lived signed cookie.
  A sign-in from a device not seen before triggers an email alert.
  """

  use Asthetix.Schema

  @type t :: %__MODULE__{}

  schema "user_devices" do
    belongs_to :user, Asthetix.Accounts.User
    field :device_hash, :string
    field :user_agent, :string
    field :first_seen_at, :utc_datetime_usec
    field :last_seen_at, :utc_datetime_usec
  end
end
