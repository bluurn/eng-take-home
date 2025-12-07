defmodule Adbox.Sim.Supervisor do
  use DynamicSupervisor
  def start_link(arg), do: DynamicSupervisor.start_link(__MODULE__, arg, name: __MODULE__)

  @impl true
  def init(_), do: DynamicSupervisor.init(strategy: :one_for_one)

  def start_sim(campaign_id) do
    spec = {Adbox.Sim.Simulator, campaign_id}
    DynamicSupervisor.start_child(__MODULE__, spec)
  end

  def stop_sim(campaign_id) do
    case Adbox.Sim.whereis(campaign_id) do
      nil -> {:error, :not_running}
      pid -> DynamicSupervisor.terminate_child(__MODULE__, pid)
    end
  end
end
