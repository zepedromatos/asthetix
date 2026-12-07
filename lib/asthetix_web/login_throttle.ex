defmodule AsthetixWeb.LoginThrottle do
  @moduledoc """
  Login abuse controls (spec 03 §1, compensating for no two-factor login):

    * per-IP rate limit on password logins;
    * per-email failure counter: progressive delay after #{5} failures,
      password login locked for the rest of the 15-minute window after #{10};
    * per-email limit on magic-link requests.

  Counters are kept per email whether or not the account exists, so responses
  don't reveal which emails are registered. The failure counter isn't reset on
  success; it simply expires with its 15-minute window.
  """

  alias Asthetix.RateLimit

  @window :timer.minutes(15)
  @delay_after 5
  @lock_after 10
  @magic_links_per_window 5

  @doc "Whether a password login attempt may proceed."
  @spec check_password_login(String.t(), String.t()) :: :ok | {:error, :locked | :rate_limited}
  def check_password_login(email, ip_hash) do
    cond do
      locked?(email) ->
        {:error, :locked}

      match?(
        {:deny, _},
        RateLimit.hit("login:ip:" <> ip_hash, :timer.minutes(1), ip_logins_per_minute())
      ) ->
        {:error, :rate_limited}

      true ->
        :ok
    end
  end

  @doc "True while password login for `email` is locked."
  @spec locked?(String.t()) :: boolean()
  def locked?(email), do: RateLimit.get(fail_key(email), @window) >= @lock_after

  @doc """
  Counts a failed password login, applying the progressive delay.
  Returns `:locked_now` on the failure that triggers the lock, otherwise `:ok`.
  """
  @spec record_failure(String.t()) :: :ok | :locked_now
  def record_failure(email) do
    count = RateLimit.inc(fail_key(email), @window)
    delay(count)
    if count == @lock_after, do: :locked_now, else: :ok
  end

  @doc "Whether another magic-link email may be sent to `email` in this window."
  @spec allow_magic_link?(String.t()) :: boolean()
  def allow_magic_link?(email) do
    match?(
      {:allow, _},
      RateLimit.hit("magic:" <> normalize(email), @window, @magic_links_per_window)
    )
  end

  defp delay(count) when count > @delay_after do
    ms =
      min(
        (count - @delay_after) * Application.get_env(:asthetix, :login_failure_delay_ms, 250),
        2_000
      )

    if ms > 0, do: Process.sleep(ms)
    :ok
  end

  defp delay(_count), do: :ok

  # Configurable because every test request shares 127.0.0.1.
  defp ip_logins_per_minute, do: Application.get_env(:asthetix, :ip_logins_per_minute, 30)

  defp fail_key(email), do: "login:fail:" <> normalize(email)
  defp normalize(email), do: email |> String.trim() |> String.downcase()
end
