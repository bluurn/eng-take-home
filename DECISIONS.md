# 📘 Design Decisions & Architecture

## Overview

This Phoenix LiveView application implements a real-time campaign monitoring system with traffic simulation. The architecture prioritizes **resilience**, **real-time updates**, and **clean separation of concerns**.

---

## 🏗️ Architecture Decisions

### 1. Context-Based Organization

**Decision:** Split business logic into two main contexts:

- `Adbox.Campaigns` - Campaign CRUD operations
- `Adbox.Traffic` - Event queries and metrics calculation

**Why:**

- Clear separation of concerns following Phoenix conventions
- Easier to test and reason about
- Enables potential future extraction into separate services

**Trade-off:** Slightly more boilerplate than putting everything in one module, but worth it for maintainability.

---

### 2. Simulation Architecture

**Decision:** Each campaign simulator runs as a supervised `GenServer` under a `DynamicSupervisor`.

**Structure:**

```
Application
├── Registry (Adbox.Sim.Registry)
├── DynamicSupervisor (Adbox.Sim.Supervisor)
│   └── Simulator GenServers (one per active campaign)
└── Pruner GenServer
```

**Why:**

- **Isolation**: Each campaign's simulator crashes independently
- **Scalability**: Can run N campaigns concurrently without blocking
- **Discoverability**: Registry enables process lookup by campaign_id
- **Clean lifecycle**: Start/stop operations are simple supervisor calls

**Trade-off:** More complex than a single GenServer managing all campaigns, but provides better fault isolation and follows OTP best practices.

---

### 3. Event Generation & Persistence

**Decision:** Generate events in batches using `Repo.insert_all/2` in a single atomic transaction.

**Implementation:**

```elixir
# Generate 20 impressions + k clicks (based on CTR)
events = impressions ++ clicks |> Enum.shuffle()
Repo.insert_all(Event, events, returning: [:id, :type, :occurred_at])
```

**Why:**

- **Atomic**: All events in a batch are written or none (no partial state)
- **Performance**: Single database round-trip vs N separate inserts
- **Realism**: Shuffling events makes the order more natural

**Trade-off:** Can't easily track individual event insertion failures, but batch atomicity is more important for data consistency.

---

### 4. Real-Time Updates via PubSub

**Decision:** Use Phoenix.PubSub with per-campaign topics (`"campaign:<id>"`).

**Flow:**

1. Simulator inserts events batch
2. Broadcasts `{:events_created, id, counts, rows}` to topic
3. LiveView receives message and updates via `stream_insert/3`

**Why:**

- **Decoupling**: Simulators don't know about LiveViews
- **Multi-session**: Multiple users can watch the same campaign
- **Efficient**: Only connected clients receive updates
- **Standard Phoenix pattern**: Well-documented and battle-tested

**Trade-off:** Messages can be lost if LiveView crashes mid-update, but metrics are re-queried from DB on mount so consistency is maintained.

---

### 5. LiveView Streams vs Assigns

**Decision:** Use `stream(:events, ...)` for the events table instead of regular assigns.

**Why:**

- **Memory efficiency**: Doesn't store full collection in LiveView state
- **Incremental updates**: Can prepend new events without re-rendering entire list
- **Built-in DOM management**: LiveView handles efficient DOM patching

**Implementation:**

```elixir
mount -> stream(:events, Traffic.recent_events(id, 100))
handle_info -> stream_insert(:events, row, at: 0)
```

**Trade-off:** Limited to 100 events in view (older events still in DB). Considered adding pagination but decided against it for MVP scope.

---

### 6. Error Handling & Resilience

**Decision:** Multi-layered error handling strategy:

#### Layer 1: Exponential Backoff

```elixir
rescue
  e ->
    Logger.error("simulator insert failed: #{inspect(e)}")
    ms = min(backoff_ms * 2, 8_000)  # Cap at 8 seconds
    Process.send_after(self(), :tick, ms)
```

**Why:** Prevents hammering the database during transient failures (network issues, connection pool exhaustion).

#### Layer 2: Transient Restart Policy

```elixir
restart: :transient  # Only restart on abnormal exits
```

**Why:** Normal stops (pausing simulation) don't trigger restart, but crashes do.

#### Layer 3: Atomic Batch Inserts

All events in a tick are written atomically—no partial batches possible.

**Why:** Maintains data consistency even if LiveView misses the broadcast.

**Trade-offs:**

- No circuit breaker (would auto-pause campaigns after N failures)
- No retry queue for failed batches (accepted for MVP)
- Could add distributed tracing for better debugging

---

### 7. Database Schema Decisions

#### Campaign Name Uniqueness

**Decision:** Use functional unique index `lower(name)` instead of `citext` extension.

```sql
create unique_index(:campaigns, ["lower(name)"], name: :campaigns_name_lower_idx)
```

**Why:**

- Achieves case-insensitive uniqueness without PostgreSQL extension
- More portable across database versions
- Explicit about behavior in the schema

**Trade-off:** Slightly more verbose than citext, but more explicit.

#### Event Retention & Pruning

**Decision:** Scheduled pruner deletes events older than configurable retention window (default 7 days).

```elixir
# Runs every 60 seconds
DELETE FROM traffic_events WHERE occurred_at < now() - interval '7 days'
```

**Why:**

- Prevents unbounded table growth
- Configurable via `config :adbox, retention_days: 7`
- Simple implementation (no need for partitioning in MVP)

**Trade-off:** Single pruner for all campaigns. With many campaigns, could add per-campaign pruning or use DB partitioning.

#### Partial Indexes for Performance

```sql
create index on traffic_events(campaign_id) where type = 'click'
create index on traffic_events(campaign_id) where type = 'impression'
```

**Why:** Metrics queries filter by type frequently—partial indexes are smaller and faster.

---

## 🎨 UI/UX Decisions

### 1. Single-Page CRUD

**Decision:** Combine list/new/edit in one LiveView using modal overlay.

**Why:**

- Fewer page transitions = smoother UX
- LiveView `live_action` params enable deep linking
- Common pattern in modern SPAs

**Trade-off:** Slightly more complex LiveView logic but better user experience.

### 2. Tailwind CSS (No Component Library)

**Decision:** Use raw Tailwind utility classes instead of daisyUI or similar.

**Why:**

- Per project guidelines (AGENTS.md)
- Full control over design
- Smaller bundle size

**Trade-off:** More manual styling work, but cleaner and more maintainable.

### 3. Empty States & Loading Indicators

**Decision:** Add explicit empty states and `phx-disable-with` on buttons.

**Why:** Better perceived performance and user feedback during async operations.

---

## 🛠️ Configuration & Extensibility

### Simulator Configuration

Made tick rate, batch size, and CTR configurable:

```elixir
config :adbox, Adbox.Sim,
  tick_ms: 1_000,  # Time between batches
  batch: 20,       # Events per batch
  ctr: 0.03        # Click-through rate
```

**Why:** Enables testing different scenarios without code changes.

**Future:** Could make these per-campaign settings in the UI.

---

## 🧪 What I Would Do With More Time

### 1. Testing Strategy

**Priority tests:**

- **Context tests**: Campaign CRUD, metrics calculation with edge cases (zero events, zero clicks)
- **Simulator tests**: Crash recovery, backoff behavior, message broadcasting
- **LiveView integration tests**: Start/stop simulation, real-time updates, concurrent users
- **Property-based tests**: CTR calculation correctness with random inputs

**Why these:** They cover the critical paths and most complex logic.

### 2. Global Dashboard

Aggregate metrics across all campaigns with auto-refresh:

- Total impressions/clicks across all active campaigns
- Average CTR
- List of campaigns sorted by performance

**Implementation:** Another LiveView subscribing to all campaign topics.

### 3. Per-Campaign Intensity Controls

Add UI controls to adjust tick rate and batch size per campaign dynamically.

**Implementation:**

- Add fields to campaign schema
- Send configuration change message to running simulator
- Update GenServer state without restart

### 4. CSV Export

Add "Export Events" button that generates CSV within retention window.

**Implementation:** Stream query results directly to CSV using `Repo.stream/1` and `NimbleCSV`.

### 5. Charts/Visualizations

Add sparklines showing impressions/clicks over time.

**Options:**

- LiveView native SVG rendering
- Phoenix.LiveView.Chart (if available)
- Lightweight JS library via hook

---

## 🤖 How I Used AI

### What AI Helped With:

1. **Initial boilerplate**: Migrations, schemas, context CRUD functions
2. **LiveView stream syntax**: Ensuring correct `phx-update="stream"` usage
3. **Tailwind classes**: Quick styling suggestions for layout
4. **Error handling patterns**: Exponential backoff implementation
5. **Documentation**: Structuring this DECISIONS.md file

### What I Reviewed/Modified:

- **Schema validations**: AI suggested basic validations, I added business-specific ones (lower(name) unique index)
- **Simulator logic**: AI provided basic GenServer structure, I added:
  - Exponential backoff
  - Configurable parameters
  - Proper child_spec with transient restart
- **LiveView streams**: AI used assigns initially, I switched to streams for better performance
- **Error messages**: Made flash messages more user-friendly

### My Decision-Making Process:

1. **Define requirements** from spec clearly
2. **Ask AI for implementation options** with trade-offs
3. **Review generated code** for edge cases and Phoenix best practices
4. **Refactor for maintainability** (e.g., extracting contexts)
5. **Test manually** and iterate

**Philosophy:** AI is excellent for boilerplate and standard patterns, but domain knowledge and architectural decisions require human judgment.

---

## 📚 Key Learnings & Trade-offs Summary

| Decision                       | Benefit                      | Trade-off                                        |
| ------------------------------ | ---------------------------- | ------------------------------------------------ |
| DynamicSupervisor per campaign | Fault isolation, scalability | More complex than single GenServer               |
| Atomic batch inserts           | Data consistency             | Can't track individual insert failures           |
| LiveView streams               | Memory efficiency            | Limited to N events in view                      |
| PubSub broadcasts              | Real-time, multi-session     | Potential message loss (mitigated by DB queries) |
| No citext extension            | Portability                  | Slightly more verbose schema                     |
| 100-event limit                | Performance                  | Older events require pagination                  |
| No tests                       | Faster development           | Less confidence in edge cases                    |

---

## 🎯 Conclusion

This implementation demonstrates:

- ✅ **Clean architecture** with proper separation of concerns
- ✅ **OTP best practices** for concurrent, fault-tolerant systems
- ✅ **Real-time UX** using LiveView and PubSub
- ✅ **Pragmatic trade-offs** between completeness and time constraints
- ✅ **Production-ready patterns** (supervision, error handling, configuration)

The application is fully functional and meets all core requirements while maintaining code quality and following Elixir/Phoenix conventions.
