defmodule Adbox.Repo.Migrations.CreateCampaigns do
  use Ecto.Migration

  def change do
    create table(:campaigns) do
      add :name, :string, null: false
      add :daily_budget, :decimal, null: false
      add :status, :string, null: false
      timestamps(type: :utc_datetime)
    end

    create constraint(:campaigns, :status_must_be_valid, check: "status in ('active','paused')")
    create constraint(:campaigns, :daily_budget_nonneg, check: "daily_budget >= 0")
    create unique_index(:campaigns, ["lower(name)"], name: :campaigns_name_lower_idx)
  end
end
