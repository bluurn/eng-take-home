defmodule AdboxWeb.CampaignLive.Index do
  use AdboxWeb, :live_view
  alias Adbox.Campaigns
  alias Adbox.Campaigns.Campaign

  @impl true
  def mount(_params, _session, socket) do
    {:ok, stream(socket, :campaigns, Campaigns.list_campaigns())}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    campaign = Campaigns.get_campaign!(id)

    socket
    |> assign(:page_title, "Edit Campaign")
    |> assign(:campaign, campaign)
    |> assign(:form, to_form(Campaigns.change_campaign(campaign)))
  end

  defp apply_action(socket, :new, _params) do
    socket
    |> assign(:page_title, "New Campaign")
    |> assign(:campaign, nil)
    |> assign(:form, to_form(Campaigns.change_campaign(%Campaign{})))
  end

  defp apply_action(socket, :index, _params) do
    socket
    |> assign(:page_title, "Campaigns")
    |> assign(:campaign, nil)
    |> assign(:form, nil)
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    campaign = Campaigns.get_campaign!(id)
    {:ok, _} = Campaigns.delete_campaign(campaign)

    {:noreply, stream_delete(socket, :campaigns, campaign)}
  end

  @impl true
  def handle_event("save", %{"campaign" => campaign_params}, socket) do
    save_campaign(socket, socket.assigns.live_action, campaign_params)
  end

  defp save_campaign(socket, :edit, campaign_params) do
    case Campaigns.update_campaign(socket.assigns.campaign, campaign_params) do
      {:ok, campaign} ->
        {:noreply,
         socket
         |> put_flash(:info, "Campaign updated successfully")
         |> stream_insert(:campaigns, campaign)
         |> push_patch(to: ~p"/")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end

  defp save_campaign(socket, :new, campaign_params) do
    case Campaigns.create_campaign(campaign_params) do
      {:ok, campaign} ->
        {:noreply,
         socket
         |> put_flash(:info, "Campaign created successfully")
         |> stream_insert(:campaigns, campaign, at: 0)
         |> push_patch(to: ~p"/")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end
end
