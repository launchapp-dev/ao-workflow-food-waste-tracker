# Food Waste Tracker — Agent Context

This is an autonomous food waste reduction pipeline. Agents working in this repo
manage a daily scan of perishable grocery inventory, route items to sell/markdown/donate/compost
actions, coordinate food bank pickups, and produce environmental impact reports.

## How the Pipeline Works

1. **scan-inventory** (command): Validates data files exist, creates output directories.
2. **categorize-urgency** (inventory-scanner): Reads `data/inventory/current-stock.json`
   and `data/inventory/temperature-log.json`, computes adjusted days-to-expiry per item,
   buckets into urgency tiers. Writes `data/urgency/urgency-YYYY-MM-DD.json`.
3. **predict-spoilage** (spoilage-predictor): Applies shelf-life models and temperature
   stress to refine predictions. Writes `data/predictions/spoilage-YYYY-MM-DD.json`.
4. **route-actions** (action-router, DECISION GATE): Assigns each item an action.
   Emits `verdict=rework` if >20% of critical/urgent items have low confidence.
   Writes `data/actions/actions-YYYY-MM-DD.json`.
5. **coordinate-donations** (donation-coordinator): Matches donate items to food bank
   partners. Writes `output/donations/manifest-YYYY-MM-DD.{json,md}`.
6. **generate-daily-report** (impact-reporter): Produces `output/reports/daily-YYYY-MM-DD.md`.
7. **update-impact-ledger** (command): Appends today's metrics to `data/ledger/impact-ledger.json`.

## Date Convention

All file names use today's UTC date in YYYY-MM-DD format. Agents should call
`date -u +%Y-%m-%d` or use the current date from context to construct file paths.

## Key Config Files

- `config/shelf-life-models.yaml` — shelf life ranges and temperature sensitivity per food category
- `config/food-bank-partners.yaml` — partner organizations, capacity, pickup schedules
- `config/markdown-rules.yaml` — discount tiers by days remaining
- `config/impact-factors.yaml` — CO2 coefficients, meals-per-kg, tax deduction rates

## Decision Contract (route-actions phase)

The action-router must emit a JSON decision with these required fields:
```json
{
  "verdict": "proceed | rework",
  "reasoning": "...",
  "actions_summary": {
    "sell_full_price": 0,
    "markdown": 0,
    "donate": 0,
    "compost": 0
  },
  "total_items_routed": 0,
  "estimated_value_recovered": 0.00,
  "estimated_meals_donated": 0,
  "confidence": "high | medium | low"
}
```

## Action Routing Rules

| Days Remaining | Action | Notes |
|---|---|---|
| > 5 days | sell_full_price | No action needed |
| 3-5 days | markdown | 30-50% discount per markdown-rules.yaml |
| 1-2 days | donate | Only if food bank has capacity + cold chain intact |
| 1-2 days (no bank) | markdown_75 | 75% discount fallback |
| 0 or past | compost | Record weight for CO2 impact |
| cold chain broken + meat/dairy/deli | compost | Never donate temperature-compromised perishables |
| low confidence >20% | rework | Send back to predict-spoilage with specific data gaps listed |

## Memory MCP Usage

- **spoilage-predictor** stores/reads: `spoilage_pattern_{category}` (historical offset per category)
- **donation-coordinator** stores/reads: `partner_allocation_{partner_id}_{YYYY-WW}` (weekly capacity used)
- **impact-reporter** reads: rolling average data stored by previous runs

## Output Directories

```
data/scans/          ← raw scan artifacts (created by validate-inventory.sh)
data/urgency/        ← urgency tier results per day
data/predictions/    ← spoilage prediction results per day
data/actions/        ← action plan per day
output/donations/    ← donation manifests (JSON + Markdown)
output/reports/      ← daily and weekly reports
data/ledger/         ← cumulative impact ledger (append-only)
```

## Running the Pipeline Manually

```bash
ao daemon start
ao workflow run daily-waste-scan
ao workflow run weekly-impact-report
ao workflow run donation-audit
```
