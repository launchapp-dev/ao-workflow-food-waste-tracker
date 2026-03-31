#!/bin/bash
# validate-inventory.sh
# Validates that required data files exist and are non-empty before the pipeline begins.
# Run at the start of every daily scan workflow.

set -e

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

echo "=== Food Waste Tracker — Inventory Validation ==="
echo "Project root: $PROJECT_ROOT"
echo "Run date: $(date -u +%Y-%m-%d)"
echo ""

ERRORS=0

check_file() {
  local path="$1"
  local desc="$2"
  if [ ! -f "$path" ]; then
    echo "ERROR: Missing required file: $path ($desc)"
    ERRORS=$((ERRORS + 1))
  elif [ ! -s "$path" ]; then
    echo "ERROR: Empty file: $path ($desc)"
    ERRORS=$((ERRORS + 1))
  else
    echo "  OK: $path"
  fi
}

echo "Checking required data files..."
check_file "data/inventory/current-stock.json"   "Current inventory"
check_file "data/inventory/temperature-log.json" "Temperature log"
check_file "config/shelf-life-models.yaml"       "Shelf-life models"
check_file "config/food-bank-partners.yaml"      "Food bank partners"
check_file "config/markdown-rules.yaml"          "Markdown rules"
check_file "config/impact-factors.yaml"          "Impact factors"
check_file "data/ledger/impact-ledger.json"      "Impact ledger"
echo ""

echo "Checking output directories..."
for dir in data/scans data/urgency data/predictions data/actions output/donations output/reports; do
  mkdir -p "$dir"
  echo "  OK: $dir"
done
echo ""

if [ "$ERRORS" -gt 0 ]; then
  echo "FAILED: $ERRORS validation error(s). Fix missing files before running the pipeline."
  exit 1
fi

# Validate JSON files are parseable
echo "Validating JSON syntax..."
for f in data/inventory/current-stock.json data/inventory/temperature-log.json data/ledger/impact-ledger.json; do
  if command -v jq &>/dev/null; then
    if jq empty "$f" 2>/dev/null; then
      echo "  OK JSON: $f"
    else
      echo "ERROR: Invalid JSON in $f"
      ERRORS=$((ERRORS + 1))
    fi
  fi
done
echo ""

if [ "$ERRORS" -gt 0 ]; then
  echo "FAILED: JSON validation errors. Fix before running pipeline."
  exit 1
fi

ITEM_COUNT=$(jq '.items | length' data/inventory/current-stock.json 2>/dev/null || echo "unknown")
echo "Inventory loaded: $ITEM_COUNT items in current-stock.json"
echo ""
echo "Validation complete. Pipeline ready to run."
