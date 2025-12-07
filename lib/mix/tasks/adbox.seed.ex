defmodule Mix.Tasks.Adbox.Seed do
  @moduledoc """
  Seeds demo campaigns and optionally starts simulators for active ones.
  """

  @shortdoc "Seeds demo campaigns"

  use Mix.Task
  import Ecto.Query

  @requirements ["app.start"]

  @impl Mix.Task
  def run(args) do
    {opts, _} = OptionParser.parse!(args, switches: [start: :boolean])

    alias Adbox.{Repo, Campaigns, Campaigns.Campaign}

    demos = [
      %{name: "Demo Campaign - Alpha", daily_budget: Decimal.new("100.00"), status: :active},
      %{name: "Demo Campaign - Beta", daily_budget: Decimal.new("50.00"), status: :paused},
      %{name: "Demo Campaign - Gamma", daily_budget: Decimal.new("75.00"), status: :active}
    ]

    Mix.shell().info("Seeding demo campaigns...")

    for attrs <- demos do
      case Campaigns.create_campaign(attrs) do
        {:ok, campaign} ->
          Mix.shell().info("  ✓ Created: #{campaign.name}")

        {:error, changeset} ->
          if changeset.errors[:name] do
            Mix.shell().info("  - Already exists: #{attrs.name}")
          else
            Mix.shell().error("  ✗ Failed: #{attrs.name} - #{inspect(changeset.errors)}")
          end
      end
    end

    if opts[:start] do
      Mix.shell().info("\nStarting simulators for active campaigns...")

      active_campaigns = Repo.all(from c in Campaign, where: c.status == ^:active)

      for campaign <- active_campaigns do
        case Adbox.Sim.start(campaign.id) do
          {:ok, _pid} ->
            Mix.shell().info("  ✓ Started simulator for: #{campaign.name}")

          {:error, {:already_started, _pid}} ->
            Mix.shell().info("  - Already running: #{campaign.name}")

          {:error, reason} ->
            Mix.shell().error("  ✗ Failed to start: #{campaign.name} - #{inspect(reason)}")
        end
      end
    end

    Mix.shell().info("\nSeeding complete!")
  end
end
