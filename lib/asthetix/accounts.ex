defmodule Asthetix.Accounts do
  @moduledoc """
  The Accounts context.
  """

  import Ecto.Query, warn: false
  alias Asthetix.Repo

  alias Asthetix.Accounts.{User, UserDevice, UserNotifier, UserToken}

  ## Database getters

  @doc """
  Gets a user by email.

  ## Examples

      iex> get_user_by_email("foo@example.com")
      %User{}

      iex> get_user_by_email("unknown@example.com")
      nil

  """
  def get_user_by_email(email) when is_binary(email) do
    Repo.get_by(User, email: email)
  end

  @doc """
  Gets a user by email and password.

  ## Examples

      iex> get_user_by_email_and_password("foo@example.com", "correct_password")
      %User{}

      iex> get_user_by_email_and_password("foo@example.com", "invalid_password")
      nil

  """
  def get_user_by_email_and_password(email, password)
      when is_binary(email) and is_binary(password) do
    user = Repo.get_by(User, email: email)
    if User.valid_password?(user, password), do: user
  end

  @doc """
  Gets a single user.

  Raises `Ecto.NoResultsError` if the User does not exist.

  ## Examples

      iex> get_user!(123)
      %User{}

      iex> get_user!(456)
      ** (Ecto.NoResultsError)

  """
  def get_user!(id), do: Repo.get!(User, id)

  ## User registration

  @doc """
  Registers a user.

  ## Examples

      iex> register_user(%{field: value})
      {:ok, %User{}}

      iex> register_user(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def register_user(attrs) do
    %User{}
    |> User.email_changeset(attrs)
    |> Repo.insert()
  end

  ## Settings

  @doc """
  Checks whether the user is in sudo mode.

  The user is in sudo mode when the last authentication was done no further
  than 20 minutes ago. The limit can be given as second argument in minutes.
  """
  def sudo_mode?(user, minutes \\ -20)

  def sudo_mode?(%User{authenticated_at: ts}, minutes) when is_struct(ts, DateTime) do
    DateTime.after?(ts, DateTime.utc_now() |> DateTime.add(minutes, :minute))
  end

  def sudo_mode?(_user, _minutes), do: false

  @doc """
  Returns an `%Ecto.Changeset{}` for changing the user email.

  See `Asthetix.Accounts.User.email_changeset/3` for a list of supported options.

  ## Examples

      iex> change_user_email(user)
      %Ecto.Changeset{data: %User{}}

  """
  def change_user_email(user, attrs \\ %{}, opts \\ []) do
    User.email_changeset(user, attrs, opts)
  end

  @doc """
  Updates the user email using the given token.

  If the token matches, the user email is updated and the token is deleted.
  """
  def update_user_email(user, token) do
    context = "change:#{user.email}"

    Repo.transact(fn ->
      with {:ok, query} <- UserToken.verify_change_email_token_query(token, context),
           %UserToken{sent_to: email} <- Repo.one(query),
           {:ok, user} <- Repo.update(User.email_changeset(user, %{email: email})),
           {_count, _result} <-
             Repo.delete_all(from(UserToken, where: [user_id: ^user.id, context: ^context])) do
        {:ok, user}
      else
        _ -> {:error, :transaction_aborted}
      end
    end)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for changing the user password.

  See `Asthetix.Accounts.User.password_changeset/3` for a list of supported options.

  ## Examples

      iex> change_user_password(user)
      %Ecto.Changeset{data: %User{}}

  """
  def change_user_password(user, attrs \\ %{}, opts \\ []) do
    User.password_changeset(user, attrs, opts)
  end

  @doc """
  Updates the user password.

  Returns a tuple with the updated user, as well as a list of expired tokens.

  ## Examples

      iex> update_user_password(user, %{password: ...})
      {:ok, {%User{}, [...]}}

      iex> update_user_password(user, %{password: "too short"})
      {:error, %Ecto.Changeset{}}

  """
  def update_user_password(user, attrs) do
    user
    |> User.password_changeset(attrs)
    |> update_user_and_delete_all_tokens()
  end

  ## Session

  @doc """
  Generates a session token.
  """
  def generate_user_session_token(user) do
    {token, user_token} = UserToken.build_session_token(user)
    Repo.insert!(user_token)
    token
  end

  @doc """
  Gets the user with the given signed token.

  If the token is valid `{user, token_inserted_at}` is returned, otherwise `nil` is returned.
  """
  def get_user_by_session_token(token) do
    {:ok, query} = UserToken.verify_session_token_query(token)
    Repo.one(query)
  end

  @doc """
  Gets the user with the given magic link token.
  """
  def get_user_by_magic_link_token(token) do
    with {:ok, query} <- UserToken.verify_magic_link_token_query(token),
         {user, _token} <- Repo.one(query) do
      user
    else
      _ -> nil
    end
  end

  @doc """
  Logs the user in by magic link.

  There are three cases to consider:

  1. The user has already confirmed their email. They are logged in
     and the magic link is expired.

  2. The user has not confirmed their email and no password is set.
     In this case, the user gets confirmed, logged in, and all tokens -
     including session ones - are expired. In theory, no other tokens
     exist but we delete all of them for best security practices.

  3. The user has not confirmed their email but a password is set.
     This cannot happen in the default implementation but may be the
     source of security pitfalls. See the "Mixing magic link and password registration" section of
     `mix help phx.gen.auth`.
  """
  def login_user_by_magic_link(token) do
    {:ok, query} = UserToken.verify_magic_link_token_query(token)

    case Repo.one(query) do
      # Prevent session fixation attacks by disallowing magic links for unconfirmed users with password
      {%User{confirmed_at: nil, hashed_password: hash}, _token} when not is_nil(hash) ->
        raise """
        magic link log in is not allowed for unconfirmed users with a password set!

        This cannot happen with the default implementation, which indicates that you
        might have adapted the code to a different use case. Please make sure to read the
        "Mixing magic link and password registration" section of `mix help phx.gen.auth`.
        """

      {%User{confirmed_at: nil} = user, _token} ->
        user
        |> User.confirm_changeset()
        |> update_user_and_delete_all_tokens()

      {user, token} ->
        Repo.delete!(token)
        {:ok, {user, []}}

      nil ->
        {:error, :not_found}
    end
  end

  @doc ~S"""
  Delivers the update email instructions to the given user.

  ## Examples

      iex> deliver_user_update_email_instructions(user, current_email, &url(~p"/users/settings/confirm-email/#{&1}"))
      {:ok, %{to: ..., body: ...}}

  """
  def deliver_user_update_email_instructions(%User{} = user, current_email, update_email_url_fun)
      when is_function(update_email_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "change:#{current_email}")

    Repo.insert!(user_token)
    UserNotifier.deliver_update_email_instructions(user, update_email_url_fun.(encoded_token))
  end

  @doc """
  Delivers the magic link login instructions to the given user.
  """
  def deliver_login_instructions(%User{} = user, magic_link_url_fun)
      when is_function(magic_link_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "login")
    Repo.insert!(user_token)
    UserNotifier.deliver_login_instructions(user, magic_link_url_fun.(encoded_token))
  end

  @doc """
  Deletes the signed token with the given context.
  """
  def delete_user_session_token(token) do
    Repo.delete_all(from(UserToken, where: [token: ^token, context: "session"]))
    :ok
  end

  ## Authentication seam (spec 03 §1)

  @doc """
  Checks email + password. All password logins go through here, so a second
  factor can be added later without touching callers.
  """
  @spec authenticate(String.t(), String.t()) ::
          {:ok, User.t()} | {:error, :invalid_credentials | :second_factor_required}
  def authenticate(email, password) when is_binary(email) and is_binary(password) do
    case get_user_by_email_and_password(email, password) do
      nil ->
        {:error, :invalid_credentials}

      user ->
        if second_factor_required?(user),
          do: {:error, :second_factor_required},
          else: {:ok, user}
    end
  end

  @doc """
  Whether `user` must complete a second factor. Two-factor login is deferred
  from the MVP (spec 08 §9, gate G2); enabling it means setting
  `config :asthetix, :require_second_factor, true` and adding the TOTP flow.
  """
  @spec second_factor_required?(User.t()) :: boolean()
  def second_factor_required?(%User{}),
    do: Application.get_env(:asthetix, :require_second_factor, false) == true

  ## Devices and new-sign-in alerts (spec 03 §1)

  @doc """
  Records that `user` signed in from the device identified by `device_id`
  (a random value from a signed cookie; only its hash is stored).

  Returns `{:known, device}` or `{:new, device, devices_seen_before}`.
  """
  @spec record_login_device(User.t(), String.t(), String.t() | nil) ::
          {:known, UserDevice.t()} | {:new, UserDevice.t(), non_neg_integer()}
  def record_login_device(%User{} = user, device_id, user_agent) when is_binary(device_id) do
    hash = :sha256 |> :crypto.hash(device_id) |> Base.encode16(case: :lower)
    now = DateTime.utc_now()
    user_agent = user_agent && String.slice(user_agent, 0, 255)

    case Repo.get_by(UserDevice, user_id: user.id, device_hash: hash) do
      %UserDevice{} = device ->
        device =
          device
          |> Ecto.Changeset.change(last_seen_at: now, user_agent: user_agent)
          |> Repo.update!()

        {:known, device}

      nil ->
        seen_before = Repo.aggregate(from(d in UserDevice, where: d.user_id == ^user.id), :count)

        device =
          Repo.insert!(%UserDevice{
            user_id: user.id,
            device_hash: hash,
            user_agent: user_agent,
            first_seen_at: now,
            last_seen_at: now
          })

        {:new, device, seen_before}
    end
  end

  @doc """
  Emails `user` about a sign-in from a new device, with a single-use link to
  end all sessions.
  """
  def deliver_new_device_alert(%User{} = user, details, end_sessions_url_fun)
      when is_function(end_sessions_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "end_sessions")
    Repo.insert!(user_token)
    UserNotifier.deliver_new_device_alert(user, details, end_sessions_url_fun.(encoded_token))
  end

  @doc "The user an end-all-sessions token belongs to, or nil if invalid or expired."
  @spec get_user_by_end_sessions_token(String.t()) :: User.t() | nil
  def get_user_by_end_sessions_token(token) do
    with {:ok, query} <- UserToken.verify_end_sessions_token_query(token),
         %User{} = user <- Repo.one(query) do
      user
    else
      _ -> nil
    end
  end

  @doc """
  Ends every session of the token's user and consumes the token.
  Returns the deleted session tokens so their LiveViews can be disconnected.
  """
  @spec end_all_sessions(String.t()) ::
          {:ok, {User.t(), [UserToken.t()]}} | {:error, :invalid_token}
  def end_all_sessions(token) do
    case get_user_by_end_sessions_token(token) do
      nil ->
        {:error, :invalid_token}

      user ->
        Repo.transact(fn ->
          sessions =
            Repo.all(
              from(t in UserToken, where: t.user_id == ^user.id and t.context == "session")
            )

          Repo.delete_all(
            from(t in UserToken,
              where: t.user_id == ^user.id and t.context in ["session", "end_sessions"]
            )
          )

          {:ok, {user, sessions}}
        end)
    end
  end

  @doc "Tells the account owner (if the email exists) that password login is temporarily locked."
  def deliver_lockout_notice(email) when is_binary(email) do
    case get_user_by_email(email) do
      %User{} = user -> UserNotifier.deliver_lockout_notice(user)
      nil -> {:ok, :no_user}
    end
  end

  ## Token helper

  defp update_user_and_delete_all_tokens(changeset) do
    Repo.transact(fn ->
      with {:ok, user} <- Repo.update(changeset) do
        tokens_to_expire = Repo.all_by(UserToken, user_id: user.id)

        Repo.delete_all(from(t in UserToken, where: t.id in ^Enum.map(tokens_to_expire, & &1.id)))

        {:ok, {user, tokens_to_expire}}
      end
    end)
  end
end
