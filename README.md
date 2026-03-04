# Claude Costs

A lightweight Rails app that tracks the cost of every [Claude Code](https://docs.anthropic.com/en/docs/claude-code) session. It uses a `SessionEnd` hook to automatically capture token usage from transcripts, computes cost based on per-model pricing, and gives you a dashboard to see spending grouped by repository and day.

It runs locally on your machine, stores everything in SQLite, and is designed to start on boot and stay running in the background.

## How it works

```
Claude Code session ends
        │
        ▼
SessionEnd hook fires
        │
        ▼
track_session_cost.sh
  ├── reads session_id, transcript_path, cwd from stdin
  ├── parses the .jsonl transcript file
  │     ├── aggregates token usage (input, output, cache read, cache creation)
  │     ├── identifies the dominant model (most output tokens)
  │     ├── extracts git branch and session timestamps
  │     └── sums turn durations
  └── POSTs JSON to http://localhost:9292/api/sessions
        │
        ▼
Rails app receives the data
  ├── computes cost using per-model pricing
  ├── upserts by session_id (safe to re-run)
  └── stores in SQLite
```

Claude Code stores a JSONL transcript for every session at `~/.claude/projects/<project>/<session-id>.jsonl`. Each assistant message in the transcript includes a `usage` object with token counts. The hook parses all of these, sums them up, and sends the totals to the Rails API.

### About cost accuracy

**All costs are estimates.** Claude Code's `SessionEnd` hook does not include cost or billing data — it only provides the `session_id`, `transcript_path`, and `cwd`. The transcripts themselves contain token counts per API call but no dollar amounts either (the `costUSD` field in usage stats is always `0`).

So we compute cost locally by multiplying token counts by Anthropic's published per-million-token rates. Costs are prefixed with `~` in the dashboard to make this clear. The estimates should be close to your actual bill but may differ slightly due to:

- Pricing changes not yet reflected in the app
- Rounding differences
- Special pricing tiers or volume discounts on your account

If Anthropic adds actual cost data to the `SessionEnd` hook or transcripts in the future, the app will use it automatically (the API accepts an optional `cost_usd` field, and sessions with a real cost won't show the `~` prefix).

### Pricing table

Costs are estimated using Anthropic's published per-million-token pricing:

| Model | Input | Output | Cache read | Cache creation |
|-------|------:|-------:|-----------:|---------------:|
| claude-opus-4-6 | $15.00 | $75.00 | $1.50 | $18.75 |
| claude-sonnet-4-6 | $3.00 | $15.00 | $0.30 | $3.75 |
| claude-sonnet-4-5-20250929 | $3.00 | $15.00 | $0.30 | $3.75 |
| claude-haiku-4-5-20251001 | $0.80 | $4.00 | $0.08 | $1.00 |

To update pricing or add new models, edit the `PRICING` hash in `app/models/session.rb`.

### What gets tracked

Each session record stores:

- **session_id** - Claude Code's unique session UUID
- **repository** - derived from the working directory (last 2 path components, e.g. `myorg/myapp`)
- **branch** - the git branch active during the session
- **model** - the dominant model used (the one with the most output tokens)
- **input_tokens, output_tokens, cache_read_tokens, cache_creation_tokens** - aggregated across all API calls in the session
- **duration_seconds** - total active turn duration (not wall-clock time)
- **started_at** - timestamp of the first transcript entry
- **billing_type** - `vertex` (Google Cloud), `bedrock` (AWS), `claude` (direct Anthropic API/plan), or `unknown`
- **cost_usd** - estimated cost in USD (prefixed with `~` in the UI)
- **cost_estimated** - whether the cost is an estimate (`true`) or actual (`false`)

## Setup

### Prerequisites

- Ruby 3.x
- Bundler
- Python 3 (used by the hook script to parse JSON)
- curl (used by the hook script to POST data)

### 1. Clone and install

```bash
git clone <repo-url> ~/claude-costs
cd ~/claude-costs
bundle install
```

### 2. Set your timezone

Edit `config/application.rb` and change the timezone to yours:

```ruby
config.time_zone = "America/New_York"  # change to your timezone
```

Run `rake time:zones:all` to see all available timezone names.

### 3. Create the database

```bash
bin/rails db:prepare
```

For production mode:

```bash
SECRET_KEY_BASE=$(bin/rails secret) RAILS_ENV=production bin/rails db:prepare
```

### 4. Backfill existing sessions

If you've been using Claude Code already, import your existing transcript history:

```bash
bin/rails runner bin/backfill
```

Or in production:

```bash
SECRET_KEY_BASE=<your-key> RAILS_ENV=production bin/rails runner bin/backfill
```

This scans `~/.claude/projects/` for all transcript JSONL files and imports them. It's safe to run multiple times — existing sessions are skipped by `session_id`.

### 5. Install the SessionEnd hook

Copy the hook script to your Claude config directory:

```bash
mkdir -p ~/.claude/hooks
cp hooks/track_session_cost.sh ~/.claude/hooks/track_session_cost.sh
chmod +x ~/.claude/hooks/track_session_cost.sh
```

Then add the hook to your **global** Claude Code settings at `~/.claude/settings.json`:

```json
{
  "hooks": {
    "SessionEnd": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "$HOME/.claude/hooks/track_session_cost.sh",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

If you already have a `hooks` key in your settings, just add the `SessionEnd` entry alongside your existing hooks.

The hook runs synchronously so it completes before the process exits. The 10-second timeout prevents it from hanging if the server is down.

### 6. Start the server

#### Option A: Run manually

```bash
bin/rails server -p 9292
```

#### Option B: Run as a background service (macOS)

Create a launchd plist to start the server automatically on login and keep it running:

```bash
# Generate a secret key
bin/rails secret
```

Create `~/Library/LaunchAgents/com.claude-costs.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.claude-costs</string>
  <key>WorkingDirectory</key>
  <string>/full/path/to/claude-costs</string>
  <key>ProgramArguments</key>
  <array>
    <string>/full/path/to/ruby</string>
    <string>bin/rails</string>
    <string>server</string>
    <string>-p</string>
    <string>9292</string>
    <string>-e</string>
    <string>production</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>RAILS_ENV</key>
    <string>production</string>
    <key>SECRET_KEY_BASE</key>
    <string>YOUR_GENERATED_SECRET_KEY</string>
    <key>HOME</key>
    <string>/Users/youruser</string>
  </dict>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>StandardOutPath</key>
  <string>/full/path/to/claude-costs/log/launchd.log</string>
  <key>StandardErrorPath</key>
  <string>/full/path/to/claude-costs/log/launchd.err.log</string>
</dict>
</plist>
```

Replace the paths with your actual paths. To find your Ruby binary path:

```bash
# If using asdf:
asdf where ruby $(asdf current ruby | awk '{print $2}')
# e.g. /Users/you/.asdf/installs/ruby/3.3.4/bin/ruby

# If using rbenv:
rbenv which ruby

# If using system ruby:
which ruby
```

If you use asdf or rbenv, you may also need to set `GEM_HOME`, `GEM_PATH`, and `PATH` in the plist's `EnvironmentVariables` section, since launchd doesn't load your shell profile. Example for asdf:

```xml
<key>PATH</key>
<string>/Users/you/.asdf/installs/ruby/3.3.4/bin:/usr/local/bin:/usr/bin:/bin</string>
<key>GEM_HOME</key>
<string>/Users/you/.asdf/installs/ruby/3.3.4/lib/ruby/gems/3.3.0</string>
<key>GEM_PATH</key>
<string>/Users/you/.asdf/installs/ruby/3.3.4/lib/ruby/gems/3.3.0</string>
```

Before loading the service, precompile assets for production:

```bash
SECRET_KEY_BASE=dummy RAILS_ENV=production bin/rails assets:precompile
```

Then load the service:

```bash
launchctl load ~/Library/LaunchAgents/com.claude-costs.plist
```

Verify it's running:

```bash
curl http://localhost:9292/up
# Should return a green page (200 OK)
```

#### Option C: Run as a systemd service (Linux)

Create `~/.config/systemd/user/claude-costs.service`:

```ini
[Unit]
Description=Claude Costs Tracker
After=network.target

[Service]
Type=simple
WorkingDirectory=/full/path/to/claude-costs
Environment=RAILS_ENV=production
Environment=SECRET_KEY_BASE=YOUR_GENERATED_SECRET_KEY
ExecStart=/full/path/to/ruby bin/rails server -p 9292
Restart=always
RestartSec=5

[Install]
WantedBy=default.target
```

```bash
systemctl --user daemon-reload
systemctl --user enable claude-costs
systemctl --user start claude-costs
```

## Usage

Open [http://localhost:9292](http://localhost:9292) in your browser.

### Dashboard

The main dashboard shows:

- **Total cost** for the selected date range
- **Session count** and number of repositories
- **Cost by repository** with links to drill down
- **Daily cost** with visual bar chart
- **Recent sessions** table with model, tokens, duration, and cost

Use the date filter at the top right to narrow the range.

### Repository view

Click any repository name to see its dedicated view with daily cost breakdown and all sessions for that repo.

### Sessions list

The `/sessions` page shows all sessions in reverse chronological order.

### API

The hook posts to `POST /api/sessions` with this JSON payload:

```json
{
  "session_id": "uuid",
  "repository": "org/repo",
  "branch": "main",
  "model": "claude-opus-4-6",
  "billing_type": "vertex",
  "input_tokens": 12000,
  "output_tokens": 5000,
  "cache_read_tokens": 800000,
  "cache_creation_tokens": 50000,
  "duration_seconds": 300,
  "started_at": "2025-03-04T15:00:00Z"
}
```

If you have access to actual cost data, you can pass `cost_usd` directly:

```json
{
  "session_id": "uuid",
  "cost_usd": 1.23,
  ...
}
```

When `cost_usd` is provided, the session is marked as having an actual (non-estimated) cost and won't show the `~` prefix.

It upserts by `session_id`, so re-posting the same session updates it rather than creating a duplicate.

You can also use this API to integrate with other tools or scripts.

## Managing the service

```bash
# macOS
launchctl unload ~/Library/LaunchAgents/com.claude-costs.plist   # stop
launchctl load ~/Library/LaunchAgents/com.claude-costs.plist     # start

# Linux
systemctl --user stop claude-costs
systemctl --user start claude-costs
systemctl --user restart claude-costs

# Check logs (macOS)
tail -f ~/claude-costs/log/launchd.log

# Check logs (Linux)
journalctl --user -u claude-costs -f
```

## Customizing the hook URL

By default, the hook posts to `http://localhost:9292/api/sessions`. To change this (e.g., if you run the server on a different port or host), set the environment variable:

```bash
export CLAUDE_COST_TRACKER_URL="http://localhost:4000/api/sessions"
```

## Tech stack

- Ruby on Rails 8
- SQLite (via Solid Cache + Solid Queue)
- Tailwind CSS
- Turbo (Hotwire)
- No JavaScript frameworks, no build step beyond Tailwind

## License

MIT
