defmodule AsthetixWeb.ErrorFilter do
  @moduledoc """
  Reduces ErrorTracker context to fields that identify the failing code path,
  not the person (CLAUDE.md rule 8, spec 05).

  Kept: request method, path (with token-like segments redacted), LiveView
  module and event name. Dropped: params, query string, headers, IP, LiveView
  URI and event params.

  The exception *message* is stored by ErrorTracker as-is; exceptions must not
  interpolate personal data. Reviewed again in M5 (pre-rollout gate).
  """

  @behaviour ErrorTracker.Filter

  @keep ~w(request.method request.path live_view.view live_view.event)
  @uuid ~r/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i
  @tokenish ~r/\A[A-Za-z0-9_\-]{20,}\z/

  @impl ErrorTracker.Filter
  def sanitize(context) when is_map(context) do
    context
    |> Map.take(@keep)
    |> Map.update("request.path", nil, &redact_path/1)
    |> Map.reject(fn {_k, v} -> is_nil(v) end)
  end

  @doc "Replaces token-like path segments (magic links, email change) with `[REDACTED]`."
  @spec redact_path(String.t() | nil) :: String.t() | nil
  def redact_path(path) when is_binary(path) do
    path
    |> String.split("/")
    |> Enum.map_join("/", fn segment ->
      if Regex.match?(@tokenish, segment) and not Regex.match?(@uuid, segment),
        do: "[REDACTED]",
        else: segment
    end)
  end

  def redact_path(other), do: other
end
