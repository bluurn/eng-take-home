defmodule Adbox.Repo.Migrations.CreateTrafficEvents do
  use Ecto.Migration

  def change do
    create table(:traffic_events) do
      add :campaign_id, references(:campaigns, on_delete: :delete_all), null: false
      add :type, :string, null: false
      add :occurred_at, :utc_datetime, null: false, default: fragment("now()")
      add :metadata, :map, null: false, default: %{}
    end

    create index(:traffic_events, [:campaign_id, :occurred_at], name: :idx_events_recent)

    create index(:traffic_events, [:campaign_id],
             where: "type = 'click'",
             name: :idx_events_clicks
           )

    create index(:traffic_events, [:campaign_id],
             where: "type = 'impression'",
             name: :idx_events_impressions
           )

    create constraint(:traffic_events, :type_must_be_valid,
             check: "type in ('impression','click')"
           )
  end
end
