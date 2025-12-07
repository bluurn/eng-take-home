defmodule Adbox.Campaigns.Campaign do
  use Ecto.Schema
  import Ecto.Changeset

  schema "campaigns" do
    field :name, :string
    field :daily_budget, :decimal
    field :status, Ecto.Enum, values: [:active, :paused]
    timestamps(type: :utc_datetime)
  end

  def changeset(campaign, attrs) do
    campaign
    |> cast(attrs, [:name, :daily_budget, :status])
    |> validate_required([:name, :daily_budget, :status])
    |> validate_number(:daily_budget, greater_than_or_equal_to: 0)
    |> unique_constraint(:name, name: :campaigns_name_lower_idx)
    |> check_constraint(:status, name: :status_must_be_valid)
  end
end
