defmodule Adbox.Sim.Simulator do
  use GenServer
  require Logger
  alias Adbox.Repo
  alias Adbox.Traffic.Event
  @default %{tick_ms: 1_000, batch: 20, ctr: 0.03}

  def start_link(campaign_id),
    do: GenServer.start_link(__MODULE__, campaign_id, name: Adbox.Sim.Registry.via(campaign_id))

  @impl true
  def init(campaign_id) do
    config = Application.get_env(:adbox, Adbox.Sim, [])

    cfg =
      @default
      |> Map.merge(Enum.into(config, %{}))

    state = Map.merge(cfg, %{campaign_id: campaign_id, backoff_ms: cfg.tick_ms})
    send(self(), :tick)
    {:ok, state}
  end

  @impl true
  def handle_info(:tick, %{campaign_id: id} = s) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    n = s.batch
    k = sample_clicks(n, s.ctr)

    events =
      (List.duplicate(%{campaign_id: id, type: :impression, occurred_at: now}, n) ++
         List.duplicate(%{campaign_id: id, type: :click, occurred_at: now}, k))
      |> Enum.shuffle()

    try do
      {_, rows} = Repo.insert_all(Event, events, returning: [:id, :type, :occurred_at])

      Phoenix.PubSub.broadcast(
        Adbox.PubSub,
        topic(id),
        {:events_created, id, summarize(rows), rows}
      )

      Process.send_after(self(), :tick, s.tick_ms)
      {:noreply, %{s | backoff_ms: s.tick_ms}}
    rescue
      e ->
        Logger.error("simulator insert failed: #{inspect(e)}")
        ms = min(s.backoff_ms * 2, 8_000)
        Process.send_after(self(), :tick, ms)
        {:noreply, %{s | backoff_ms: ms}}
    end
  end

  defp summarize(rows) do
    clicks = Enum.count(rows, &(&1.type == :click))
    imps = Enum.count(rows, &(&1.type == :impression))
    %{clicks: clicks, impressions: imps}
  end

  defp topic(id), do: "campaign:" <> to_string(id)

  defp sample_clicks(n, p) when n <= 0 or p <= 0.0, do: 0
  defp sample_clicks(n, p) when p >= 1.0, do: n

  defp sample_clicks(n, p) do
    Enum.reduce(1..n, 0, fn _, acc -> if :rand.uniform() < p, do: acc + 1, else: acc end)
  end

  def child_spec(campaign_id) do
    %{
      id: {__MODULE__, campaign_id},
      start: {__MODULE__, :start_link, [campaign_id]},
      restart: :transient,
      shutdown: 5_000
    }
  end
end
