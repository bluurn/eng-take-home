defmodule Adbox.Traffic.Pruner do
  use GenServer
  import Ecto.Query
  alias Adbox.{Repo, Traffic.Event}

  def start_link(_), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  @impl true
  def init(:ok) do
    schedule()
    {:ok, %{}}
  end

  @impl true
  def handle_info(:prune, state) do
    days = Application.get_env(:adbox, :retention_days, 7)
    cutoff = DateTime.utc_now() |> DateTime.add(-days * 86_400, :second)
    from(e in Event, where: e.occurred_at < ^cutoff) |> Repo.delete_all()
    schedule()
    {:noreply, state}
  end

  defp schedule, do: Process.send_after(self(), :prune, 60_000)
end
