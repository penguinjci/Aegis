#!/bin/sh
set -e

if [ ! -f /app/config/config.yaml ]; then
    echo "FATAL: /app/config/config.yaml not found"
    exit 1
fi

if [ -z "$BINANCE_API_KEY" ] || [ -z "$BINANCE_API_SECRET" ]; then
    echo "FATAL: BINANCE_API_KEY and BINANCE_API_SECRET must be set"
    exit 1
fi

exec python -m aegis.main
