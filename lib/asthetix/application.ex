defmodule Asthetix.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      AsthetixWeb.Telemetry,
      Asthetix.Repo,
      {Asthetix.RateLimit, clean_period: :timer.minutes(10)},
      {DNSCluster, query: Application.get_env(:asthetix, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Asthetix.PubSub},
      # Start a worker by calling: Asthetix.Worker.start_link(arg)
      # {Asthetix.Worker, arg},
      # Start to serve requests, typically the last entry
      AsthetixWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Asthetix.Supervisor]

    with {:ok, pid} <- Supervisor.start_link(children, opts),
         :ok <- Asthetix.DbGuard.verify() do
      {:ok, pid}
    end
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    AsthetixWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
