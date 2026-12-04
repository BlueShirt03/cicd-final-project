#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

export DEPLOY_DIR="${DEPLOY_DIR:-$HOME/inventory-production}"

ENV_FILE="$DEPLOY_DIR/.env"
IMAGE_URL="ghcr.io/blueshirt03/cicd-final-project"

if [ ! -f "$ENV_FILE" ]; then
    echo "Error: Deployment environment file not found." >&2
    exit 1
fi

# Determine the active environment from Nginx
ACTIVE_ENV=$("$SCRIPT_DIR/get-active.sh")

# Identify the rollback environment
case "$ACTIVE_ENV" in
    blue)
        TARGET_ENV="green"
        TARGET_PREFIX="GREEN"
        ;;
    green)
        TARGET_ENV="blue"
        TARGET_PREFIX="BLUE"
        ;;
    *)
        echo "Error: Invalid active environment." >&2
        exit 1
        ;;
esac

echo "Active environment: $ACTIVE_ENV"
echo "Rollback environment: $TARGET_ENV"

# Retrieve the standby deployment metadata
IMAGE_REF=$(awk -F= \
    -v key="${TARGET_PREFIX}_IMAGE" \
    '$1 == key {print $2}' "$ENV_FILE")

COMMIT_SHA=$(awk -F= \
    -v key="${TARGET_PREFIX}_COMMIT_SHA" \
    '$1 == key {print $2}' "$ENV_FILE")

IMAGE_DIGEST="${IMAGE_REF#*@}"

# Validate deployment metadata
if [[ "$IMAGE_REF" != "$IMAGE_URL@$IMAGE_DIGEST" ]] ||
   [[ ! "$IMAGE_DIGEST" =~ ^sha256:[a-f0-9]{64}$ ]] ||
   [[ ! "$COMMIT_SHA" =~ ^[a-f0-9]{40}$ ]]; then
    echo "Error: Invalid rollback deployment metadata." >&2
    exit 1
fi

echo "Rollback image: $IMAGE_REF"
echo "Rollback commit: $COMMIT_SHA"

# Validate the standby environment
"$SCRIPT_DIR/validate.sh" \
    "$TARGET_ENV" "$IMAGE_DIGEST" "$COMMIT_SHA"

# Switch production traffic
"$SCRIPT_DIR/switch.sh" "$TARGET_ENV"

# Confirm rollback
echo "========================================"
echo "Rollback completed successfully."
echo "Active environment: $("$SCRIPT_DIR/get-active.sh")"
echo "Restored commit: $COMMIT_SHA"
echo "========================================"