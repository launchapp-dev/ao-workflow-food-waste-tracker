#!/bin/bash
# update-ledger.sh
# Reads today's actions file and appends today's metrics to the cumulative impact ledger.
# Run after generate-daily-report phase each day.

set -e

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

TODAY=$(date -u +%Y-%m-%d)
ACTIONS_FILE="data/actions/actions-${TODAY}.json"
LEDGER_FILE="data/ledger/impact-ledger.json"

echo "=== Updating Impact Ledger for $TODAY ==="

if [ ! -f "$ACTIONS_FILE" ]; then
  echo "ERROR: Actions file not found: $ACTIONS_FILE"
  echo "Skipping ledger update — run route-actions phase first."
  exit 1
fi

if ! command -v jq &>/dev/null; then
  echo "WARNING: jq not installed. Cannot update ledger automatically."
  echo "Please install jq (brew install jq) and re-run."
  exit 1
fi

# Extract today's metrics from the actions file
DONATED_KG=$(jq '[.items[] | select(.action == "donate") | .weight_kg] | add // 0' "$ACTIONS_FILE")
COMPOSTED_KG=$(jq '[.items[] | select(.action == "compost") | .weight_kg] | add // 0' "$ACTIONS_FILE")
MARKDOWN_ITEMS=$(jq '[.items[] | select(.action | startswith("markdown"))] | length' "$ACTIONS_FILE")
TOTAL_EXPIRING_KG=$(jq '[.items[] | .weight_kg] | add // 0' "$ACTIONS_FILE")

# Load impact factors
MEALS_PER_KG=$(python3 -c "import yaml, sys; d=yaml.safe_load(open('config/impact-factors.yaml')); print(d['waste']['kg_per_meal'])" 2>/dev/null || echo "0.5")
CO2_PER_KG=$(python3 -c "import yaml, sys; d=yaml.safe_load(open('config/impact-factors.yaml')); print(d['waste']['co2_per_kg_landfill'])" 2>/dev/null || echo "2.5")

DIVERTED_KG=$(echo "$DONATED_KG + $COMPOSTED_KG" | bc 2>/dev/null || python3 -c "print($DONATED_KG + $COMPOSTED_KG)")
MEALS=$(python3 -c "print(int($DONATED_KG / $MEALS_PER_KG))")
CO2_AVOIDED=$(python3 -c "print(round($DIVERTED_KG * $CO2_PER_KG, 1))")
VALUE_RECOVERED=$(jq '.summary.estimated_value_recovered // 0' "$ACTIONS_FILE")

# Build today's ledger entry
TODAY_ENTRY=$(jq -n \
  --arg date "$TODAY" \
  --argjson donated_kg "$DONATED_KG" \
  --argjson composted_kg "$COMPOSTED_KG" \
  --argjson diverted_kg "$DIVERTED_KG" \
  --argjson meals "$MEALS" \
  --argjson co2 "$CO2_AVOIDED" \
  --argjson value "$VALUE_RECOVERED" \
  --argjson total "$TOTAL_EXPIRING_KG" \
  '{
    date: $date,
    food_donated_kg: $donated_kg,
    food_composted_kg: $composted_kg,
    food_diverted_kg: $diverted_kg,
    meals_donated: $meals,
    co2_avoided_kg: $co2,
    value_recovered_usd: $value,
    total_expiring_kg: $total,
    waste_reduction_rate_percent: (if $total > 0 then (($diverted_kg / $total) * 100 | round) else 0 end)
  }')

# Check if entry for today already exists; if so, skip
EXISTING=$(jq --arg date "$TODAY" '.daily_entries[] | select(.date == $date) | .date' "$LEDGER_FILE" 2>/dev/null || echo "")

if [ -n "$EXISTING" ]; then
  echo "Entry for $TODAY already exists in ledger. Skipping."
else
  # Append to daily_entries and update cumulative totals
  jq --argjson entry "$TODAY_ENTRY" \
    --argjson diverted "$DIVERTED_KG" \
    --argjson meals "$MEALS" \
    --argjson co2 "$CO2_AVOIDED" \
    --argjson value "$VALUE_RECOVERED" \
    '.daily_entries += [$entry] |
     .cumulative.food_diverted_kg += $diverted |
     .cumulative.meals_donated += $meals |
     .cumulative.co2_avoided_kg += $co2 |
     .cumulative.value_recovered_usd += $value' \
    "$LEDGER_FILE" > "${LEDGER_FILE}.tmp" && mv "${LEDGER_FILE}.tmp" "$LEDGER_FILE"

  echo "Ledger updated:"
  echo "  Food diverted today: ${DIVERTED_KG} kg (${DONATED_KG} donated + ${COMPOSTED_KG} composted)"
  echo "  Meals donated: ${MEALS}"
  echo "  CO2 avoided: ${CO2_AVOIDED} kg CO2e"
  echo "  Value recovered: \$${VALUE_RECOVERED}"
fi

echo ""
CUMULATIVE_DIVERTED=$(jq '.cumulative.food_diverted_kg' "$LEDGER_FILE")
CUMULATIVE_MEALS=$(jq '.cumulative.meals_donated' "$LEDGER_FILE")
echo "Cumulative totals:"
echo "  Total food diverted: ${CUMULATIVE_DIVERTED} kg"
echo "  Total meals donated: ${CUMULATIVE_MEALS}"
echo ""
echo "Ledger update complete."
