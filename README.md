# Food Waste Reduction Pipeline

An autonomous food waste management system that tracks perishable inventory, predicts spoilage with temperature-adjusted models, routes items to the highest-value action (sell / markdown / donate / compost), coordinates food bank donations, and produces daily and weekly impact reports — all running on a 6 AM daily schedule with zero human intervention.

> **The problem**: Retail food waste costs the US economy $400 billion annually. 30-40% of food produced never gets eaten. Most of it ends up in landfills where it generates methane — a greenhouse gas 80x more potent than CO2 over 20 years.

---

## How It Works

```
                     ┌──────────────────────────────────────────┐
                     │           DAILY WASTE SCAN (6 AM)         │
                     └──────────────────────────────────────────┘

  ┌─────────────────┐
  │  scan-inventory │  (command) Validate files, init run, create output dirs
  └────────┬────────┘
           ▼
  ┌─────────────────────┐
  │  categorize-urgency  │  inventory-scanner (haiku) — compute days-to-expiry,
  │                     │  apply temperature adjustments, bucket into tiers:
  └────────┬────────────┘  CRITICAL / URGENT / WATCH / SAFE / FRESH
           ▼
  ┌──────────────────┐
  │  predict-spoilage │  spoilage-predictor (sonnet) — apply shelf-life models,
  │                  │  temperature stress calculations, historical memory patterns
  └────────┬─────────┘
           ▼
  ┌──────────────────┐    low confidence
  │   route-actions   │ ─────────────────► predict-spoilage (rework, max 2x)
  │                  │
  │  DECISION GATE   │  action-router (opus) — assigns each item:
  └────────┬─────────┘  sell / markdown / donate / compost
           │ proceed
           ▼
  ┌────────────────────┐
  │ coordinate-donations│  donation-coordinator (sonnet) — match to food bank
  │                    │  partners, generate manifests, schedule pickups
  └────────┬───────────┘
           ▼
  ┌────────────────────┐
  │ generate-daily-    │  impact-reporter (haiku) — daily report with CO2,
  │ report             │  meals donated, cost recovered, 4-week trend comparison
  └────────┬───────────┘
           ▼
  ┌────────────────────┐
  │ update-impact-     │  (command) Append today's metrics to cumulative ledger
  │ ledger             │
  └────────────────────┘

                     ┌──────────────────────────────────────────┐
                     │      WEEKLY IMPACT REPORT (Mon 8 AM)      │
                     └──────────────────────────────────────────┘
  scan-inventory ──► compile-weekly-report (7-day aggregate, trends, recommendations)

                     ┌──────────────────────────────────────────┐
                     │     DONATION AUDIT (run on-demand)        │
                     └──────────────────────────────────────────┘
  scan-donations ──► reconcile-donations ──► compile-audit-report
```

---

## Quick Start

```bash
cd examples/food-waste-tracker
ao daemon start

# Watch the daily scan run (or trigger it now)
ao workflow run daily-waste-scan
ao daemon stream --pretty

# Run a manual weekly report
ao workflow run weekly-impact-report

# Audit past donations
ao workflow run donation-audit
```

Reports appear in `output/reports/`. Donation manifests in `output/donations/`.

---

## Agents

| Agent | Model | Role |
|---|---|---|
| **inventory-scanner** | `claude-haiku-4-5` | Reads stock data, computes days-to-expiry with temperature adjustments, buckets items into urgency tiers |
| **spoilage-predictor** | `claude-sonnet-4-6` | Applies shelf-life models + temperature stress history; uses memory MCP to recall category-level patterns |
| **action-router** | `claude-opus-4-6` | Decision gate — assigns sell/markdown/donate/compost action per item; emits rework if confidence is too low |
| **donation-coordinator** | `claude-sonnet-4-6` | Matches donate-flagged items to food bank partners by capacity, category, and pickup schedule |
| **impact-reporter** | `claude-haiku-4-5` | Generates daily/weekly reports; tracks CO2 avoided, meals donated, cost recovered vs. 4-week rolling average |

---

## AO Features Demonstrated

- **Scheduled workflows** — daily at 6 AM, weekly on Monday 8 AM
- **Decision routing** — `route-actions` emits `rework` → loops back to `predict-spoilage` (max 2 attempts)
- **Decision contracts** — structured JSON verdict with required fields: `verdict`, `actions_summary`, `confidence`
- **Multi-model pipeline** — Haiku for fast scanning/reporting, Sonnet for prediction/coordination, Opus for the decision gate
- **Memory MCP persistence** — `spoilage-predictor` and `donation-coordinator` accumulate knowledge across runs
- **Command phases** — shell scripts for validation and ledger updates (no agent overhead for deterministic ops)
- **Multiple workflows** — `daily-waste-scan`, `weekly-impact-report`, `donation-audit` — all sharing agents and phases

---

## Configuration

### Food Bank Partners (`config/food-bank-partners.yaml`)
Add or modify partner organizations, their accepted food categories, weekly capacity, and pickup schedules.

### Shelf-Life Models (`config/shelf-life-models.yaml`)
Adjust typical shelf life, temperature thresholds, and sensitivity factors per food category.

### Markdown Rules (`config/markdown-rules.yaml`)
Configure discount tiers by days remaining (default: 30% at 4-5 days, 50% at 2-3 days, 75% at 1 day).

### Impact Factors (`config/impact-factors.yaml`)
Tune CO2 coefficients, meals-per-kg conversion, tax deduction rates, and average retail values per category.

---

## Output

```
output/
├── reports/
│   ├── daily-2026-03-31.md          ← "37 kg diverted, 74 meals donated today"
│   ├── weekly-2026-W13.md           ← Week-over-week trends + recommendations
│   └── donation-audit-2026-03-31.md ← Partner pickup confirmation rates
└── donations/
    ├── manifest-2026-03-31.json     ← Structured manifest for systems integration
    └── manifest-2026-03-31.md       ← Printable driver manifest
```

---

## Requirements

**No external API keys needed.** This example runs entirely with local tools.

| Requirement | Purpose |
|---|---|
| `ao daemon` | Agent orchestration runtime |
| `jq` | JSON processing in shell scripts (`brew install jq`) |
| `python3` | YAML parsing in update-ledger script (standard on macOS/Linux) |
| `python3-yaml` | YAML parsing (`pip install pyyaml`) |

**MCP servers** (auto-installed via npx):
- `@modelcontextprotocol/server-filesystem` — file read/write
- `@modelcontextprotocol/server-sequential-thinking` — structured reasoning
- `@modelcontextprotocol/server-memory` — persistent state across runs

---

## Extending

- **Slack alerts**: Add `@modelcontextprotocol/server-slack` to agents.yaml and have `generate-daily-report` post a summary to `#food-waste-ops`
- **POS integration**: Replace `data/inventory/current-stock.json` with a command phase that pulls from your POS API nightly
- **More food banks**: Add entries to `config/food-bank-partners.yaml` — no code changes needed
- **Email manifests**: Add a command phase after `coordinate-donations` that uses `curl` to POST manifests to a mail relay
