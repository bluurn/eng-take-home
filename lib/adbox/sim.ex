defmodule Adbox.Sim do
  def whereis(id), do: GenServer.whereis(Adbox.Sim.Registry.via(id))
  def start(id), do: Adbox.Sim.Supervisor.start_sim(id)
  def stop(id), do: Adbox.Sim.Supervisor.stop_sim(id)
end
