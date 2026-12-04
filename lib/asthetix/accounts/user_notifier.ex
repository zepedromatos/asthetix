defmodule Asthetix.Accounts.UserNotifier do
  @moduledoc """
  Account emails (login links, email change, new-device alerts, lockout notices).
  Emails never contain health data or clinic names (spec 06 §1).
  """

  import Swoosh.Email

  alias Asthetix.Accounts.User
  alias Asthetix.Mailer

  # Delivers the email using the application mailer.
  @doc """
  New-device sign-in alert (spec 03 §1). No health data, no clinic names.
  """
  def deliver_new_device_alert(user, %{at: at, user_agent: user_agent}, end_sessions_url) do
    deliver(user.email, "New sign-in to your Asthetix account", """

    ==============================

    Hi #{user.email},

    Your Asthetix account was just signed in to from a device we haven't seen before.

    When: #{Calendar.strftime(at, "%Y-%m-%d %H:%M UTC")}
    Device: #{user_agent || "unknown"}

    If this was you, you can ignore this email.

    If it wasn't, end all sessions now and then change your password:

    #{end_sessions_url}

    ==============================
    """)
  end

  @doc "Password login temporarily locked after repeated failures (spec 03 §1)."
  def deliver_lockout_notice(user) do
    deliver(user.email, "Too many sign-in attempts on your Asthetix account", """

    ==============================

    Hi #{user.email},

    There were too many failed password sign-in attempts on your account, so
    password sign-in is paused for 15 minutes.

    If this was you, wait a few minutes or sign in with an email link instead.
    If it wasn't, someone may be trying to guess your password. Consider changing it.

    ==============================
    """)
  end

  defp deliver(recipient, subject, body) do
    email =
      new()
      |> to(recipient)
      |> from({"Asthetix", "contact@example.com"})
      |> subject(subject)
      |> text_body(body)

    with {:ok, _metadata} <- Mailer.deliver(email) do
      {:ok, email}
    end
  end

  @doc """
  Deliver instructions to update a user email.
  """
  def deliver_update_email_instructions(user, url) do
    deliver(user.email, "Update email instructions", """

    ==============================

    Hi #{user.email},

    You can change your email by visiting the URL below:

    #{url}

    If you didn't request this change, please ignore this.

    ==============================
    """)
  end

  @doc """
  Deliver instructions to log in with a magic link.
  """
  def deliver_login_instructions(user, url) do
    case user do
      %User{confirmed_at: nil} -> deliver_confirmation_instructions(user, url)
      _ -> deliver_magic_link_instructions(user, url)
    end
  end

  defp deliver_magic_link_instructions(user, url) do
    deliver(user.email, "Log in instructions", """

    ==============================

    Hi #{user.email},

    You can log into your account by visiting the URL below:

    #{url}

    If you didn't request this email, please ignore this.

    ==============================
    """)
  end

  defp deliver_confirmation_instructions(user, url) do
    deliver(user.email, "Confirmation instructions", """

    ==============================

    Hi #{user.email},

    You can confirm your account by visiting the URL below:

    #{url}

    If you didn't create an account with us, please ignore this.

    ==============================
    """)
  end
end
