#!/usr/bin/env bash

set -euo pipefail

URL="http://localhost:8080/health"
DURATION=60

SUCCESS=0
FAILED=0
SECONDS=0

echo "Starting production availability test..."
echo "Target: $URL"
echo "Duration: $DURATION seconds"
echo "========================================"

while [ "$SECONDS" -lt "$DURATION" ]; do

    if curl -fsS --max-time 2 "$URL" 2>/dev/null |
        jq -e '.status == "healthy"' > /dev/null; then
        SUCCESS=$((SUCCESS + 1))
    else
        FAILED=$((FAILED + 1))
        echo "Failed request at $(date)"
    fi

    sleep 0.1

done

TOTAL=$((SUCCESS + FAILED))

SUCCESS_RATE=$(awk -v s="$SUCCESS" -v t="$TOTAL" \
    'BEGIN {printf "%.2f", (s/t)*100}')

echo "========================================"
echo "Downtime Test Results"
echo "========================================"
echo "Total requests: $TOTAL"
echo "Successful requests: $SUCCESS"
echo "Failed requests: $FAILED"
echo "Success rate: $SUCCESS_RATE%"
echo "========================================"

if [ "$FAILED" -gt 0 ]; then
    exit 1
fi