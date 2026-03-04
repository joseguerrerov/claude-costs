# CLAUDE.md

## Project overview

Claude Costs is a lightweight Rails 8 app that tracks spending on Claude Code sessions. A `SessionEnd` hook parses transcript files, computes token costs, and POSTs them to a local API. The dashboard shows cost grouped by repository, day, and billing type.

Stack: Rails 8, SQLite (Solid Cache + Solid Queue), Tailwind CSS, Turbo. No JS frameworks.

## Commands

```bash
bin/rails server -p 9292                          # Start dev server
bin/rails runner bin/backfill                      # Import existing transcripts
bin/rails db:migrate                              # Run migrations
RAILS_ENV=production SECRET_KEY_BASE=<key> bin/rails db:migrate  # Production migrations
RAILS_ENV=production SECRET_KEY_BASE=dummy bin/rails assets:precompile  # Rebuild assets
```

## Architecture

Single model app. One table, one API endpoint, two dashboard pages.

### Data flow

```
Claude Code session ends
  → SessionEnd hook (hooks/track_session_cost.sh)
  → Parses ~/.claude/projects/<project>/<session>.jsonl
  → POST /api/sessions (JSON)
  → Rails upserts by session_id
```

### Key files

- `app/models/session.rb` — Single model. Contains `PRICING` hash (per-model token costs) and `BILLING_TYPES`. Cost is computed in `computed_cost`, not stored from the hook.
- `app/controllers/dashboard_controller.rb` — Main dashboard and per-repo views. Filtering by repo, billing type, date range.
- `app/controllers/api/sessions_controller.rb` — `POST /api/sessions`. Upserts by `session_id`. Skip CSRF.
- `app/views/dashboard/` — `index.html.erb` (main dashboard), `repository.html.erb` (repo drill-down), `_date_filter.html.erb` (filter form), `_sessions_table.html.erb` (shared table partial).
- `hooks/track_session_cost.sh` — Bash + Python3 script. Reads hook JSON from stdin, parses JSONL transcript, POSTs to API. Installed at `~/.claude/hooks/`.
- `bin/backfill` — Ruby script run via `bin/rails runner`. Scans all `~/.claude/projects/` transcripts and imports them. Safe to re-run (skips existing session_ids).
- `config/puma.rb` — Defaults to port 9292.

### Schema

```
sessions
  session_id      string    NOT NULL, unique index
  repository      string    NOT NULL, indexed
  branch          string
  billing_type    string    default: "unknown" (vertex, bedrock, claude, unknown)
  model           string    (claude-opus-4-6, claude-sonnet-4-6, etc.)
  cost_usd        decimal   precision: 10, scale: 6
  input_tokens    integer
  output_tokens   integer
  cache_read_tokens    integer
  cache_creation_tokens integer
  duration_seconds     integer
  started_at      datetime  compound index with repository
```

### Billing type detection

Determined from `requestId` in transcript entries:
- Contains `vrtx` → `vertex` (Google Cloud Vertex AI)
- Contains `bedrock` → `bedrock` (AWS Bedrock)
- Anything else → `claude` (direct Anthropic API or Claude plan)

### Pricing

Defined in `Session::PRICING`. Per-million-token rates. When adding new models, add an entry there. Unknown models fall back to Sonnet pricing.

## Conventions

- No JS beyond Turbo/Stimulus. Keep it server-rendered.
- Tailwind for all styling. No custom CSS files.
- SQLite only. No Postgres, no Redis.
- The app runs locally as a background service (macOS launchd or Linux systemd). Not designed for multi-user deployment.
- Timezone is configured in `config/application.rb` (`America/New_York`).
- The hook script uses Python3 for JSON parsing — it's a dependency.

## Deployment

Runs locally via launchd (`~/Library/LaunchAgents/com.claude-costs.plist`). Production mode with `RAILS_ENV=production`. See README.md for full setup.

```bash
# Restart after code changes
launchctl unload ~/Library/LaunchAgents/com.claude-costs.plist
launchctl load ~/Library/LaunchAgents/com.claude-costs.plist
```

After any code change in production mode, you must restart the service since Rails eager-loads and caches code. If views or assets changed, also run `assets:precompile` before restarting.
