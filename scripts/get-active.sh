#!/usr/bin/env bash

set -euo pipefail


DEPLOY_DIR="${DEPLOY_DIR:-$HOME/inventory-production}"
NGINX_CONFIG="$DEPLOY_DIR/nginx/nginx.conf"

if [ ! -f "$NGINX_CONFIG" ]; then
    echo "Error: Nginx configuration not found." >&2
    exit 1
fi

ACTIVE_ENV=$(awk '
    $1 == "upstream" && $2 == "production_backend" {
        upstream = 1
        next
    }

    upstream && $1 == "}" {
        upstream = 0
    }

    upstream && $1 == "server" {
        print $2
    }
' "$NGINX_CONFIG")

case "$ACTIVE_ENV" in
    blue:8000\;)
        echo "blue"
        ;;

    green:8000\;)
        echo "green"
        ;;

    *)
        echo "Error: Unable to determine active environment." >&2
        exit 1
        ;;
esac