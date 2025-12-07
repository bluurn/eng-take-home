defmodule Adbox.Traffic.Event do
  use Ecto.Schema
  import Ecto.Changeset

  schema "traffic_events" do
    field :type, Ecto.Enum, values: [:impression, :click]
    field :occurred_at, :utc_datetime
    field :metadata, :map, default: %{}
    belongs_to :campaign, Adbox.Campaigns.Campaign
  end

  def changeset(event, attrs) do
    event
    |> cast(attrs, [:type, :occurred_at, :metadata, :campaign_id])
    |> validate_required([:type, :occurred_at, :campaign_id])
  end
end
