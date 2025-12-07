defmodule AdboxWeb.CampaignLive.Show do
  use AdboxWeb, :live_view
  alias Adbox.{Campaigns, Traffic, Sim}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    campaign_id = String.to_integer(id)

    if connected?(socket) do
      Phoenix.PubSub.subscribe(Adbox.PubSub, topic(campaign_id))
    end

    campaign = Campaigns.get_campaign!(campaign_id)
    events = Traffic.recent_events(campaign_id, 100)
    metrics = Traffic.counts(campaign_id)
    running = Sim.whereis(campaign_id) != nil

    {:ok,
     socket
     |> assign(:campaign, campaign)
     |> assign(:metrics, metrics)
     |> assign(:running, running)
     |> stream(:events, events)}
  end

  @impl true
  def handle_event("start_sim", _params, socket) do
    case Sim.start(socket.assigns.campaign.id) do
      {:ok, _pid} ->
        {:noreply,
         socket
         |> assign(:running, true)
         |> put_flash(:info, "Simulator started successfully")}

      {:error, {:already_started, _pid}} ->
        {:noreply,
         socket
         |> assign(:running, true)
         |> put_flash(:info, "Simulator is already running")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Failed to start simulator: #{inspect(reason)}")}
    end
  end

  @impl true
  def handle_event("stop_sim", _params, socket) do
    case Sim.stop(socket.assigns.campaign.id) do
      :ok ->
        {:noreply,
         socket
         |> assign(:running, false)
         |> put_flash(:info, "Simulator stopped")}

      {:error, :not_running} ->
        {:noreply,
         socket
         |> assign(:running, false)
         |> put_flash(:info, "Simulator was not running")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Failed to stop simulator: #{inspect(reason)}")}
    end
  end

  @impl true
  def handle_info({:events_created, _id, counts, rows}, socket) do
    socket = Enum.reduce(rows, socket, fn row, acc -> stream_insert(acc, :events, row, at: 0) end)

    m = socket.assigns.metrics

    new_metrics = %{
      clicks: m.clicks + counts.clicks,
      impressions: m.impressions + counts.impressions
    }

    ctr =
      if new_metrics.impressions == 0, do: 0.0, else: new_metrics.clicks / new_metrics.impressions

    {:noreply, assign(socket, :metrics, Map.put(new_metrics, :ctr, ctr))}
  end

  defp topic(id), do: "campaign:" <> to_string(id)
end
