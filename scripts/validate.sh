#!/usr/bin/env bash

set -euo pipefail

# Validate arguments
if [ "$#" -ne 3 ]; then
    echo "Usage: $0 <environment> <image_digest> <commit_sha>" >&2
    exit 1
fi

TARGET_ENV="$1"
IMAGE_DIGEST="$2"
EXPECTED_COMMIT="$3"

IMAGE_URL="ghcr.io/blueshirt03/cicd-final-project"
IMAGE_REF="$IMAGE_URL@$IMAGE_DIGEST"

# Determine target environment
case "$TARGET_ENV" in
    blue)
        BASE_URL="http://127.0.0.1:8081"
        CONTAINER_NAME="inventory-blue"
        ;;
    green)
        BASE_URL="http://127.0.0.1:8082"
        CONTAINER_NAME="inventory-green"
        ;;
    *)
        echo "Error: Invalid target environment." >&2
        exit 1
        ;;
esac

echo "Validating $TARGET_ENV environment..."

# Verify container image
EXPECTED_IMAGE_ID=$(docker image inspect \
    --format '{{.Id}}' "$IMAGE_REF")

ACTUAL_IMAGE_ID=$(docker inspect \
    --format '{{.Image}}' "$CONTAINER_NAME")

if [ "$EXPECTED_IMAGE_ID" != "$ACTUAL_IMAGE_ID" ]; then
    echo "Error: Container image mismatch." >&2
    exit 1
fi

echo "Image validation passed."

# Verify application health
READY=false

for attempt in $(seq 1 30); do
    if curl --fail --silent --show-error \
        --max-time 5 "$BASE_URL/health" |
        jq -e '.status == "healthy"' > /dev/null; then

        READY=true
        break
    fi

    echo "Waiting for application: $attempt/30"
    sleep 2
done

if [ "$READY" != "true" ]; then
    echo "Error: Application is unhealthy." >&2
    exit 1
fi

echo "Health validation passed."

# Verify application availability
STATUS=$(curl --silent --show-error \
    --max-time 10 \
    --output /dev/null \
    --write-out "%{http_code}" \
    "$BASE_URL/")

test "$STATUS" = "200"

echo "Application availability passed."

# Verify deployment metadata
curl --fail --silent --show-error \
    --max-time 10 "$BASE_URL/version" |
    jq -e --arg commit "$EXPECTED_COMMIT" \
    '.environment == "production" and
     .version == "1.0.0" and
     .commit == $commit' > /dev/null

echo "Deployment metadata validation passed."

# Verify product listing
curl --fail --silent --show-error \
    --max-time 10 "$BASE_URL/products" |
    jq -e 'type == "array"' > /dev/null

echo "Product listing validation passed."

echo "========================================"
echo "All production validation checks passed."
echo "$TARGET_ENV is ready for promotion."
echo "========================================"