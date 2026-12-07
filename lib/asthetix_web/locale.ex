defmodule AsthetixWeb.Locale do
  @moduledoc """
  Picks the UI locale for each request and LiveView (spec 01: pt-PT default, en).

  Order: `?locale=` (allowlisted) → session → `Accept-Language` → default.
  The resolved locale is kept in the (session-scoped) cookie so the connected
  LiveView mount renders in the same language as the dead render.
  """

  import Plug.Conn

  @locales ~w(pt_PT en)

  @doc "Supported locales."
  @spec locales() :: [String.t()]
  def locales, do: @locales

  @doc "Default locale (pt_PT outside tests)."
  @spec default() :: String.t()
  def default do
    :asthetix
    |> Application.get_env(AsthetixWeb.Gettext, [])
    |> Keyword.get(:default_locale, "pt_PT")
  end

  @doc "BCP 47 tag for `<html lang>`."
  @spec html_lang(String.t() | nil) :: String.t()
  def html_lang(nil), do: html_lang(Gettext.get_locale(AsthetixWeb.Gettext))
  def html_lang("pt_PT"), do: "pt-PT"
  def html_lang(_), do: "en"

  ## Plug

  @behaviour Plug

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    stored = get_session(conn, :locale)

    locale =
      allowed(conn.params["locale"]) || allowed(stored) ||
        from_accept_language(get_req_header(conn, "accept-language")) || default()

    Gettext.put_locale(AsthetixWeb.Gettext, locale)

    conn
    |> assign(:locale, locale)
    |> then(&if(stored == locale, do: &1, else: put_session(&1, :locale, locale)))
  end

  ## LiveView

  @doc false
  def on_mount(:default, _params, session, socket) do
    locale = allowed(session["locale"]) || default()
    Gettext.put_locale(AsthetixWeb.Gettext, locale)
    {:cont, Phoenix.Component.assign(socket, :locale, locale)}
  end

  ## Helpers

  @doc false
  @spec allowed(term()) :: String.t() | nil
  def allowed(locale) when locale in @locales, do: locale
  def allowed(_), do: nil

  @doc false
  @spec from_accept_language([String.t()]) :: String.t() | nil
  def from_accept_language([header | _]) when is_binary(header) do
    header
    |> String.split(",")
    |> Enum.map(&(&1 |> String.split(";") |> hd() |> String.trim() |> String.downcase()))
    |> Enum.find_value(fn
      "pt" <> _ -> "pt_PT"
      "en" <> _ -> "en"
      _ -> nil
    end)
  end

  def from_accept_language(_), do: nil
end
