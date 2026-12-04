defmodule Asthetix.Accounts.UserNotifier do
  @moduledoc """
  Account emails (login links, email change, new-device alerts, lockout notices),
  sent in the locale of the current process (set per request by
  `AsthetixWeb.Locale`). Emails never contain health data or clinic names
  (spec 06 §1).
  """

  use Gettext, backend: AsthetixWeb.Gettext

  import Swoosh.Email

  alias Asthetix.Accounts.User
  alias Asthetix.Mailer

  @doc "New-device sign-in alert (spec 03 §1)."
  def deliver_new_device_alert(user, %{at: at, user_agent: user_agent}, end_sessions_url) do
    deliver(
      user.email,
      gettext("New sign-in to your Asthetix account"),
      gettext(
        "Hi %{email},\n\nYour Asthetix account was just signed in to from a device we haven't seen before.\n\nWhen: %{at}\nDevice: %{device}\n\nIf this was you, you can ignore this email.\n\nIf it wasn't, end all sessions now and then change your password:\n\n%{url}",
        email: user.email,
        at: Calendar.strftime(at, "%Y-%m-%d %H:%M UTC"),
        device: user_agent || gettext("unknown"),
        url: end_sessions_url
      )
    )
  end

  @doc "Password login temporarily locked after repeated failures (spec 03 §1)."
  def deliver_lockout_notice(user) do
    deliver(
      user.email,
      gettext("Too many sign-in attempts on your Asthetix account"),
      gettext(
        "Hi %{email},\n\nThere were too many failed password sign-in attempts on your account, so password sign-in is paused for 15 minutes.\n\nIf this was you, wait a few minutes or sign in with an email link instead.\nIf it wasn't, someone may be trying to guess your password. Consider changing it.",
        email: user.email
      )
    )
  end

  @doc """
  Deliver instructions to update a user email.
  """
  def deliver_update_email_instructions(user, url) do
    deliver(
      user.email,
      gettext("Update email instructions"),
      gettext(
        "Hi %{email},\n\nYou can change your email by visiting the URL below:\n\n%{url}\n\nIf you didn't request this change, please ignore this.",
        email: user.email,
        url: url
      )
    )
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
    deliver(
      user.email,
      gettext("Log in instructions"),
      gettext(
        "Hi %{email},\n\nYou can log into your account by visiting the URL below:\n\n%{url}\n\nIf you didn't request this email, please ignore this.",
        email: user.email,
        url: url
      )
    )
  end

  defp deliver_confirmation_instructions(user, url) do
    deliver(
      user.email,
      gettext("Confirmation instructions"),
      gettext(
        "Hi %{email},\n\nYou can confirm your account by visiting the URL below:\n\n%{url}\n\nIf you didn't create an account with us, please ignore this.",
        email: user.email,
        url: url
      )
    )
  end

  defp deliver(recipient, subject, body) do
    email =
      new()
      |> to(recipient)
      |> from(Application.get_env(:asthetix, :mail_from, {"Asthetix", "no-reply@example.com"}))
      |> subject(subject)
      |> text_body(
        "\n==============================\n\n" <> body <> "\n\n==============================\n"
      )

    with {:ok, _metadata} <- Mailer.deliver(email) do
      {:ok, email}
    end
  end
end
