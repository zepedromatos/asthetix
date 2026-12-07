defmodule Asthetix.Accounts.PasswordPolicy do
  @moduledoc """
  Rejects passwords that appear in a list of common/breached passwords
  (spec 03 §1). The list is committed (`priv/security/common_passwords.txt`) and
  loaded at compile time: no network lookups.
  """

  @path Path.join([__DIR__, "..", "..", "..", "priv", "security", "common_passwords.txt"])
  @external_resource @path

  @common @path
          |> File.read!()
          |> String.split("\n", trim: true)
          |> Enum.map(&String.downcase/1)
          |> MapSet.new()

  @doc "True if `password` (case-insensitive) is in the common-password list."
  @spec common?(String.t()) :: boolean()
  def common?(password) when is_binary(password),
    do: MapSet.member?(@common, String.downcase(password))
end
