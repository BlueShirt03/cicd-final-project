#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

export DEPLOY_DIR="${DEPLOY_DIR:-$HOME/inventory-production}"

ENV_FILE="$DEPLOY_DIR/.env"
COMPOSE_FILE="$DEPLOY_DIR/docker-compose.yml"

IMAGE_URL="ghcr.io/blueshirt03/cicd-final-project"

# Validate arguments
if [ "$#" -ne 2 ]; then
    echo "Usage: $0 <image_digest> <commit_sha>" >&2
    exit 1
fi

IMAGE_DIGEST="$1"
COMMIT_SHA="$2"

if [[ ! "$IMAGE_DIGEST" =~ ^sha256:[a-f0-9]{64}$ ]]; then
    echo "Error: Invalid image digest." >&2
    exit 1
fi

if [[ ! "$COMMIT_SHA" =~ ^[a-f0-9]{40}$ ]]; then
    echo "Error: Invalid commit SHA." >&2
    exit 1
fi

IMAGE_REF="$IMAGE_URL@$IMAGE_DIGEST"

# Verify deployment configuration
if [ ! -f "$ENV_FILE" ] || [ ! -f "$COMPOSE_FILE" ]; then
    echo "Error: Deployment configuration not found." >&2
    exit 1
fi

# Determine active and inactive environments
ACTIVE_ENV=$("$SCRIPT_DIR/get-active.sh")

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
echo "Target environment: $TARGET_ENV"
echo "Deployment image: $IMAGE_REF"
echo "Commit SHA: $COMMIT_SHA"

# Pull the new image
docker pull --platform linux/armd64 "$IMAGE_REF"

# Update inactive environment variables
TEMP_FILE=$(mktemp "$DEPLOY_DIR/.env.XXXXXX")

trap 'rm -f "$TEMP_FILE"' EXIT

awk -F= \
    -v image_key="${TARGET_PREFIX}_IMAGE" \
    -v commit_key="${TARGET_PREFIX}_COMMIT_SHA" \
    -v image="$IMAGE_REF" \
    -v commit="$COMMIT_SHA" '
    $1 == image_key {
        print image_key "=" image
        next
    }

    $1 == commit_key {
        print commit_key "=" commit
        next
    }

    { print }
' "$ENV_FILE" > "$TEMP_FILE"

# Validate updated configuration
docker compose \
    --env-file "$TEMP_FILE" \
    -f "$COMPOSE_FILE" \
    config --quiet

# Save previous configuration
cp "$ENV_FILE" "$ENV_FILE.previous"

# Apply updated environment variables
mv "$TEMP_FILE" "$ENV_FILE"

# Deploy only the inactive environment
if ! docker compose \
    --env-file "$ENV_FILE" \
    -f "$COMPOSE_FILE" \
    up -d --no-deps --force-recreate "$TARGET_ENV"; then

    echo "Error: Deployment failed." >&2
    cp "$ENV_FILE.previous" "$ENV_FILE"
    exit 1
fi

echo "Deployment to $TARGET_ENV completed."
echo "Production traffic remains on $ACTIVE_ENV."
echo "Target environment is awaiting validation."