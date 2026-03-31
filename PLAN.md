# Food Waste Tracker — Workflow Plan

## Overview

A food waste reduction pipeline that tracks perishable inventory with expiration dates, predicts spoilage risk, routes items to markdown/donate/compost actions, coordinates with food banks, and produces daily waste reduction reports with environmental impact metrics.

This is a **time-sensitive decision pipeline** — every hour matters for perishable goods. The system runs on a daily schedule, scanning inventory for items approaching expiration and taking the most value-preserving action for each.

## Agents

| Agent | Model | Role |
|---|---|---|
| **inventory-scanner** | claude-haiku-4-5 | Reads inventory data, flags items by days-to-expiry, categorizes urgency |
| **spoilage-predictor** | claude-sonnet-4-6 | Analyzes shelf-life models, temperature history, predicts actual spoilage dates vs label dates |
| **action-router** | claude-opus-4-6 | Decision gate — assigns each item an action: sell/markdown/donate/compost based on time remaining, quantity, and donation partner availability |
| **donation-coordinator** | claude-sonnet-4-6 | Matches excess inventory to food bank partners, generates donation manifests, schedules pickups |
| **impact-reporter** | claude-haiku-4-5 | Produces daily waste reduction reports, tracks cost savings, CO2 avoided, meals donated |

## MCP Servers

| Server | Purpose |
|---|---|
| `filesystem` | Read/write inventory files, config, reports |
| `sequential-thinking` | Structured reasoning for spoilage prediction and action routing |
| `memory` | Track running totals (cumulative donations, waste diverted, cost savings) across runs |

## Phase Pipeline

### Workflow: `daily-waste-scan` (default, runs daily)

```
1. scan-inventory        (command)    — Validate data files, initialize run, compute days-to-expiry
2. categorize-urgency    (agent)      — inventory-scanner: bucket items into urgency tiers
3. predict-spoilage      (agent)      — spoilage-predictor: adjust expiry predictions based on conditions
4. route-actions         (agent)      — action-router: DECISION GATE — assign sell/markdown/donate/compost
   └─ on rework → predict-spoilage   (max 2 rework attempts)
5. coordinate-donations  (agent)      — donation-coordinator: match donations to food banks, create manifests
6. generate-daily-report (agent)      — impact-reporter: daily waste reduction report
7. update-impact-ledger  (command)    — Append today's metrics to cumulative impact tracker
```

### Workflow: `weekly-impact-report`

```
1. scan-inventory        (command)    — Same init, ensures data is fresh
2. compile-weekly-report (agent)      — impact-reporter: weekly summary with trends, charts, recommendations
```

### Workflow: `donation-audit`

```
1. scan-donations        (command)    — List all donation manifests for the period
2. reconcile-donations   (agent)      — donation-coordinator: verify pickups, flag no-shows
3. compile-audit-report  (agent)      — impact-reporter: donation accountability report
```

## Decision Contract (route-actions phase)

```json
{
  "verdict": "proceed|rework",
  "reasoning": "...",
  "actions_summary": {
    "sell_full_price": 0,
    "markdown": 0,
    "donate": 0,
    "compost": 0,
    "monitor": 0
  },
  "total_items_routed": 0,
  "estimated_value_recovered": 0.00,
  "estimated_meals_donated": 0,
  "confidence": "high|medium|low"
}
```

The action-router uses these rules:
- **> 5 days to predicted spoilage**: `sell_full_price` (keep selling normally)
- **3-5 days**: `markdown` (discount 30-50% to accelerate sales)
- **1-2 days**: `donate` (route to food bank if edible, enough quantity for pickup)
- **0 days or past**: `compost` (divert from landfill)
- **Uncertain prediction (low confidence)**: `rework` — send back for better data

## Data Flow

```
data/inventory/current-stock.json           ← source inventory with expiry dates
data/inventory/temperature-log.json         ← storage condition history
config/shelf-life-models.yaml               ← expected shelf life per category
config/food-bank-partners.yaml              ← partner orgs, capacity, pickup schedules
config/markdown-rules.yaml                  ← discount tiers by days-to-expiry
config/impact-factors.yaml                  ← CO2 per kg diverted, meals per kg, cost baselines

  → data/scans/scan-{date}.json             (scan-inventory)
  → data/urgency/urgency-{date}.json        (categorize-urgency)
  → data/predictions/spoilage-{date}.json   (predict-spoilage)
  → data/actions/actions-{date}.json        (route-actions)
  → output/donations/manifest-{date}.json   (coordinate-donations)
  → output/reports/daily-{date}.md          (generate-daily-report)
  → output/reports/weekly-{date}.md         (compile-weekly-report)
  → data/ledger/impact-ledger.json          (update-impact-ledger — cumulative)
```

## Item Urgency Tiers

| Tier | Days to Expiry | Color | Action |
|---|---|---|---|
| Critical | 0-1 days | Red | Donate immediately or compost |
| Urgent | 2-3 days | Orange | Markdown for quick sale, prep donation backup |
| Watch | 4-5 days | Yellow | Markdown consideration, monitor sales velocity |
| Safe | 6-14 days | Green | Normal sales, no action needed |
| Fresh | 15+ days | Blue | Monitor only, log for trending |

## Food Categories and Shelf-Life Models

| Category | Typical Shelf Life | Temperature Sensitivity | Donation Eligible |
|---|---|---|---|
| `dairy` | 7-14 days | High (must be < 4C) | Yes, if > 1 day remaining |
| `produce` | 3-10 days | Medium | Yes, if visually acceptable |
| `bakery` | 2-5 days | Low | Yes, same-day or next-day |
| `meat-seafood` | 3-7 days | Very High (must be < 2C) | Yes, if > 1 day and cold chain intact |
| `deli-prepared` | 1-3 days | High | Yes, same-day only |
| `frozen` | 30-180 days | Critical (must be < -18C) | Yes, if packaging intact |
| `pantry` | 90-365 days | Low | Yes, generous window |

Temperature deviation accelerates spoilage:
- Each hour above threshold reduces remaining shelf life by ~4 hours (configurable per category)

## Impact Metrics Tracked

| Metric | Unit | How Calculated |
|---|---|---|
| Food diverted from landfill | kg | Sum of donated + composted weight |
| Meals donated | count | Total donated kg / 0.5 kg per meal (configurable) |
| CO2 avoided | kg CO2e | Landfill-diverted kg × 2.5 kg CO2e/kg (methane avoidance) |
| Cost recovered via markdown | $ | Sum of markdown sale revenue vs. $0 (waste) |
| Cost recovered via donation | $ | Tax deduction value = donated retail value × 0.25 (IRS enhanced deduction) |
| Total value recovered | $ | Markdown revenue + donation tax value |
| Waste reduction rate | % | (diverted / total expiring) × 100 |

## Schedule

| Schedule | Cron | Workflow |
|---|---|---|
| Daily inventory scan | `0 6 * * *` | daily-waste-scan (6 AM daily) |
| Weekly impact report | `0 8 * * 1` | weekly-impact-report (Monday 8 AM) |

## Sample Data Files

The example ships with:
- `data/inventory/current-stock.json` — 50+ items across all food categories with realistic expiry dates
- `data/inventory/temperature-log.json` — 7 days of hourly temperature readings per storage zone
- `config/shelf-life-models.yaml` — Category shelf life ranges and temperature sensitivity
- `config/food-bank-partners.yaml` — 3 local food bank partners with capacity and schedules
- `config/markdown-rules.yaml` — Discount tiers (30% at 5 days, 50% at 3 days, 75% at 1 day)
- `config/impact-factors.yaml` — CO2 factors, meal conversion, tax deduction rates

## README Outline

1. What This Does — one-paragraph hook about food waste ($400B problem)
2. How It Works — pipeline diagram showing the daily flow
3. Quick Start — `ao daemon start` and what to expect
4. Configuration — how to customize food bank partners, shelf-life models, markdown rules
5. Output — sample daily report, donation manifest, weekly impact summary
6. Architecture — agent roles, decision routing, memory persistence
7. Extending — add Slack notifications, connect to POS system, add more food banks

## Directory Structure

```
examples/food-waste-tracker/
├── .ao/workflows/
│   ├── agents.yaml
│   ├── phases.yaml
│   ├── workflows.yaml
│   ├── mcp-servers.yaml
│   └── schedules.yaml
├── config/
│   ├── shelf-life-models.yaml
│   ├── food-bank-partners.yaml
│   ├── markdown-rules.yaml
│   └── impact-factors.yaml
├── data/
│   ├── inventory/
│   │   ├── current-stock.json
│   │   └── temperature-log.json
│   ├── scans/
│   ├── urgency/
│   ├── predictions/
│   ├── actions/
│   └── ledger/
│       └── impact-ledger.json
├── output/
│   ├── donations/
│   └── reports/
├── scripts/
│   ├── validate-inventory.sh
│   └── update-ledger.sh
├── CLAUDE.md
└── README.md
```
