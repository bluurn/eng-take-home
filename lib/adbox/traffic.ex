defmodule Adbox.Traffic do
  @moduledoc """
  The Traffic context for handling events and metrics.
  """

  import Ecto.Query
  alias Adbox.Repo
  alias Adbox.Traffic.Event

  @doc """
  Returns recent events for a campaign, ordered by most recent first.
  """
  def recent_events(campaign_id, limit \\ 100) do
    Event
    |> where([e], e.campaign_id == ^campaign_id)
    |> order_by([e], desc: e.occurred_at)
    |> limit(^limit)
    |> Repo.all()
  end

  @doc """
  Returns metrics for a campaign including total impressions, clicks, and CTR.
  """
  def counts(campaign_id) do
    clicks = count_by_type(campaign_id, :click)
    imps = count_by_type(campaign_id, :impression)
    ctr = if imps == 0, do: 0.0, else: clicks / imps
    %{clicks: clicks, impressions: imps, ctr: ctr}
  end

  defp count_by_type(campaign_id, type) do
    Event
    |> where([e], e.campaign_id == ^campaign_id and e.type == ^type)
    |> select([e], count(e.id))
    |> Repo.one()
  end
end
