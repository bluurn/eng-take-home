defmodule Adbox.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    # Trap exit signals for graceful shutdown
    Process.flag(:trap_exit, true)

    children = [
      AdboxWeb.Telemetry,
      Adbox.Repo,
      {DNSCluster, query: Application.get_env(:adbox, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Adbox.PubSub},
      # Simulation infrastructure
      {Registry, keys: :unique, name: Adbox.Sim.Registry},
      Adbox.Sim.Supervisor,
      Adbox.Traffic.Pruner,
      # Start to serve requests, typically the last entry
      AdboxWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Adbox.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    AdboxWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
