defmodule Adbox.Sim.Registry do
  def via(campaign_id), do: {:via, Registry, {__MODULE__, campaign_id}}
end
