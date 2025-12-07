# Architecture Overview

This document summarizes how the app fits together, including data flow and runtime responsibilities.

## Key Components

- `Adbox.Application`: OTP root supervisor; starts Telemetry, Repo, PubSub, Registry, `Adbox.Sim.Supervisor`, `Adbox.Traffic.Pruner`, and the Phoenix endpoint.
- `Adbox.Campaigns` + `Campaign` schema: CRUD for campaigns (`name`, `daily_budget`, `status`), with unique lowercased name constraint and budget validation.
- `Adbox.Traffic` + `Traffic.Event` schema: Query helpers for recent events and aggregate counts (clicks, impressions, CTR).
- `Adbox.Sim` stack:
  - `Sim.Supervisor` (DynamicSupervisor) starts/stops per-campaign simulators.
  - `Sim.Registry` provides `:unique` via tuples to ensure one simulator per campaign.
  - `Sim.Simulator` (GenServer) generates synthetic events each tick, inserts via `Repo.insert_all/3`, broadcasts summaries via PubSub, and backs off on errors (exponential, capped).
- `Adbox.Traffic.Pruner`: GenServer running every 60s; deletes events older than `:retention_days` (default 7).
- LiveViews:
  - `CampaignLive.Index`: Streams campaign list, CRUD (create/edit/delete), uses `to_form/1` for forms.
  - `CampaignLive.Show`: Shows a campaign, subscribes to `"campaign:<id>"`, streams recent events, live metrics, and start/stop simulator.
- `AdboxWeb.Router`: Browser routes for the LiveViews.

## End-to-End Data Flow (user + simulator)

1. User opens `/` → `CampaignLive.Index` renders campaign list.
2. User clicks a campaign → `CampaignLive.Show` mounts, fetches campaign, recent events, metrics, running state, and subscribes to `"campaign:<id>"`.
3. User clicks "Start" → LiveView calls `Sim.start/1` → `Sim.Supervisor` starts `Sim.Simulator` registered via `Sim.Registry`.
4. Simulator tick:
   - Generate `n` impressions and `k` clicks, shuffle for realism.
   - `Repo.insert_all/3` into `traffic_events` (atomic batch insert).
   - Broadcast `{:events_created, id, counts, rows}` on PubSub topic.
   - Schedule next tick (backpressure-aware via `Process.send_after/3`).
5. LiveView receives broadcast:
   - `stream_insert/4` prepends new rows to `@streams.events` (bounded to recent list in UI).
   - Metrics updated in-memory (clicks, impressions, derived CTR).
6. Background pruning (every 60s): deletes rows older than retention window to keep table small.

## Data Flow Diagrams (Mermaid)

### Request + Live Update Path

```mermaid
flowchart TD
  user["User Browser"]
  endpoint["Phoenix Endpoint"]
  router["Router"]
  index["LV CampaignLive.Index"]
  show["LV CampaignLive.Show"]
  sim["Sim.Simulator"]
  dsup["Sim.Supervisor"]
  reg["Sim.Registry"]
  repo[("Adbox.Repo / Postgres")]
  pubsub["Adbox.PubSub"]

  user --> endpoint
  endpoint --> router
  router --> index
  index -->|select campaign| show
  show -->|start/stop| dsup
  dsup --> sim
  sim --> reg
  sim --> repo
  repo --> pubsub
  pubsub --> show
  show -->|LiveView diff/stream| user
```

### Simulator Tick Cycle

```mermaid
sequenceDiagram
  participant Sim as Sim.Simulator
  participant Repo as Repo (DB)
  participant PubSub as PubSub
  participant LV as CampaignLive.Show

  Sim->>Sim: :tick
  Sim->>Sim: generate impressions/clicks (shuffle)
  Sim->>Repo: insert_all(batch)
  Repo-->>Sim: {:ok, rows}
  Sim->>PubSub: broadcast {:events_created, counts, rows}
  PubSub-->>LV: deliver events
  LV->>LV: stream_insert rows
  LV->>LV: update metrics
  Sim->>Sim: schedule next tick (send_after)
  Sim->>Sim: on error -> backoff (cap 8s)
```

## Operational Notes

- Error handling: Simulator rescues insert errors, doubles backoff up to 8s, then resumes normal cadence after success.
- Pruning: Simple delete-all-older-than cutoff; sufficient for small volumes, would need chunking/partitioning at larger scale.
- Idempotency: Registry enforces one simulator per campaign; repeated start requests return `{:already_started, pid}`; stop returns `{:error, :not_running}` if absent.
- Configuration: `Adbox.Sim` defaults (`tick_ms`, `batch`, `ctr`) merged with `Application.get_env/2`; retention configurable via `:retention_days` (config).

## Persistence Model

- `campaigns`: `name` (unique lower index), `daily_budget` (>=0), `status` enum `:active|:paused`, timestamps.
- `traffic_events`: `campaign_id` FK, `type` enum `:impression|:click`, `occurred_at`, `metadata` map (unused by default). Batch inserts via simulator; pruned by age.

## LiveView Interaction Model

- Streams used for events to avoid large assigns; bounded recent list loaded on mount (100 by default).
- Metrics recomputed incrementally from broadcast counts; initial full counts fetched on mount for correctness.
- PubSub reconnection safety: on reconnect, mount re-fetches recent events and metrics from DB ensuring consistency even if broadcasts were missed.
