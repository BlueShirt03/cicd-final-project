#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

export DEPLOY_DIR="${DEPLOY_DIR:-$HOME/inventory-production}"

NGINX_CONFIG="$DEPLOY_DIR/nginx/nginx.conf"
BACKUP_CONFIG="$DEPLOY_DIR/nginx.conf.previous"

# Validate arguments
if [ "$#" -ne 1 ]; then
    echo "Usage: $0 <blue|green>" >&2
    exit 1
fi

TARGET_ENV="$1"

case "$TARGET_ENV" in
    blue)
        TARGET_PORT=8081
        TARGET_CONTAINER="inventory-blue"
        ;;
    green)
        TARGET_PORT=8082
        TARGET_CONTAINER="inventory-green"
        ;;
    *)
        echo "Error: Invalid target environment." >&2
        exit 1
        ;;
esac

echo "Target health check passed."

# Retrieve expected backend address
TARGET_IP=$(docker inspect \
    --format '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' \
    "$TARGET_CONTAINER")

test -n "$TARGET_IP"

EXPECTED_BACKEND="$TARGET_IP:8000"

# Retrieve expected commit SHA
EXPECTED_COMMIT=$(curl --fail --silent --show-error \
    --max-time 10 \
    "http://127.0.0.1:$TARGET_PORT/version" |
    jq -er '.commit')

echo "Expected backend: $EXPECTED_BACKEND"
echo "Expected commit: $EXPECTED_COMMIT"

# Determine current active environment
ACTIVE_ENV=$("$SCRIPT_DIR/get-active.sh")

if [ "$ACTIVE_ENV" = "$TARGET_ENV" ]; then
    echo "Error: $TARGET_ENV is already active." >&2
    exit 1
fi

echo "Current environment: $ACTIVE_ENV"
echo "Target environment: $TARGET_ENV"

# Verify target health before switching
curl --fail --silent --show-error \
    --max-time 10 \
    "http://127.0.0.1:$TARGET_PORT/health" |
    jq -e '.status == "healthy"' > /dev/null

echo "Target health check passed."

# Back up current Nginx configuration
cp "$NGINX_CONFIG" "$BACKUP_CONFIG"

# Restore previous route if switching fails
restore_route() {
    echo "Restoring previous route to $ACTIVE_ENV..."

    cp "$BACKUP_CONFIG" "$NGINX_CONFIG" || return 1

    docker exec inventory-nginx nginx -t || return 1
    docker exec inventory-nginx nginx -s reload || return 1

    echo "Previous configuration restored."
}

# Generate updated configuration
TEMP_CONFIG=$(mktemp "$DEPLOY_DIR/nginx/route.XXXXXX")

trap 'rm -f "$TEMP_CONFIG"' EXIT

sed "s/server $ACTIVE_ENV:8000;/server $TARGET_ENV:8000;/" \
    "$NGINX_CONFIG" > "$TEMP_CONFIG"

mv "$TEMP_CONFIG" "$NGINX_CONFIG"

# Verify the configured route
if [ "$("$SCRIPT_DIR/get-active.sh")" != "$TARGET_ENV" ]; then
    echo "Error: Route update failed." >&2
    restore_route
    exit 1
fi

# Validate Nginx configuration
if ! docker exec inventory-nginx nginx -t; then
    echo "Error: Invalid Nginx configuration." >&2
    restore_route
    exit 1
fi

# Gracefully reload Nginx
if ! docker exec inventory-nginx nginx -s reload; then
    echo "Error: Nginx reload failed." >&2
    restore_route
    exit 1
fi

echo "Nginx reload requested successfully."

# Validate production traffic
validate_traffic() {
    local headers
    local backend
    local response

    # Verify actual backend address
    headers=$(curl --fail --silent --show-error \
        --max-time 5 \
        --dump-header - \
        --output /dev/null \
        "http://127.0.0.1:8080/health") || return 1

    backend=$(echo "$headers" |
        awk 'tolower($1) == "x-backend-address:" {
            gsub(/\r/, "", $2)
            print $2
        }')

    [ "$backend" = "$EXPECTED_BACKEND" ] || return 1

    # Verify production health
    response=$(curl --fail --silent --show-error \
        --max-time 5 \
        "http://127.0.0.1:8080/health") || return 1

    echo "$response" |
        jq -e '.status == "healthy"' > /dev/null || return 1

    # Verify production commit
    response=$(curl --fail --silent --show-error \
        --max-time 5 \
        "http://127.0.0.1:8080/version") || return 1

    echo "$response" |
        jq -e --arg commit "$EXPECTED_COMMIT" \
        '.environment == "production" and
         .commit == $commit' > /dev/null || return 1
}

# Allow time for Nginx to apply the new route
for attempt in $(seq 1 10); do
    if validate_traffic; then
        echo "Traffic routing validation passed."
        echo "Production health validation passed."
        echo "Production commit validation passed."
        echo "Traffic successfully switched to $TARGET_ENV."
        exit 0
    fi

    echo "Waiting for traffic switch: $attempt/10"
    sleep 2
done

# Restore previous route if validation fails
echo "Error: Post-switch validation failed." >&2

restore_route

exit 1