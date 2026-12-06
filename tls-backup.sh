#!/usr/bin/env bash

set -euo pipefail
umask 077

BACKUP_DIR="$(dirname "$0")/tls-backup"
MODE="restore"

case "${1:-}" in
    --export)
        MODE="export"
        ;;
    "")
        ;;
    *)
        echo "Usage: $0 [--export]"
        exit 1
        ;;
esac

SECRETS=(
    "infrastructure/keycloak-auth-tls"
    "ocm-wstack/demo-tenant-ocm-tls"
    "demo-tenant/demo-tenant-pcm-tls"
)

echo "[MODE] $MODE"

for ENTRY in "${SECRETS[@]}"; do
    NAMESPACE="${ENTRY%%/*}"
    SECRET="${ENTRY#*/}"

    DIR="$BACKUP_DIR/$NAMESPACE"
    FILE="$DIR/$SECRET.json"

    if [[ "$MODE" == "export" ]]; then

        # Export
        mkdir -p "$DIR"

        if kubectl get secret "$SECRET" \
            -n "$NAMESPACE" -o json > "$FILE.tmp"; then

            if jq '{
                apiVersion,
                kind,
                metadata: {
                    name: .metadata.name,
                    namespace: .metadata.namespace
                },
                type,
                data
            }' "$FILE.tmp" > "$FILE.new"; then

                mv "$FILE.new" "$FILE"
                echo "[EXPORT] $ENTRY"

            else
                rm -f "$FILE.new"
                echo "[ERROR] Export failed: $ENTRY"
            fi

            rm -f "$FILE.tmp"

        else
            rm -f "$FILE.tmp"
            echo "[SKIP] Secret not available: $ENTRY"
        fi

    else

        # Restore only if backup exists
        if [[ ! -s "$FILE" ]]; then
            echo "[SKIP] No backup available: $ENTRY"
            continue
        fi

        if ! kubectl get namespace "$NAMESPACE" >/dev/null 2>&1; then
            kubectl create namespace "$NAMESPACE"
        fi

        EXISTING_SECRET="$(kubectl get secret "$SECRET" \
            -n "$NAMESPACE" --ignore-not-found -o name)"

        if [[ -z "$EXISTING_SECRET" ]]; then
            kubectl create -f "$FILE"
            echo "[RESTORE] $ENTRY"
        else
            echo "[SKIP] Secret already exists: $ENTRY"
        fi

    fi
done

echo "[DONE] $MODE completed"