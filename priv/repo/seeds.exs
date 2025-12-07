# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs
#
# Inside the script, you can read and write to any of your
# repositories directly:
#
#     Adbox.Repo.insert!(%Adbox.SomeSchema{})
#
# We recommend using the bang functions (`insert!`, `update!`
# and so on) as they will fail if something goes wrong.

alias Adbox.Campaigns

# Create demo campaigns
campaigns = [
  %{name: "Demo Campaign - Alpha", daily_budget: Decimal.new("100.00"), status: :active},
  %{name: "Demo Campaign - Beta", daily_budget: Decimal.new("50.00"), status: :paused},
  %{name: "Demo Campaign - Gamma", daily_budget: Decimal.new("75.00"), status: :active}
]

IO.puts("Seeding demo campaigns...")

for attrs <- campaigns do
  case Campaigns.create_campaign(attrs) do
    {:ok, campaign} ->
      IO.puts("  ✓ Created: #{campaign.name}")

    {:error, changeset} ->
      if changeset.errors[:name] do
        IO.puts("  - Already exists: #{attrs.name}")
      else
        IO.puts("  ✗ Failed: #{attrs.name}")
      end
  end
end

IO.puts("\nSeeding complete!")
