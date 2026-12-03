#!/usr/bin/env bash

set -euo pipefail
BACKUP_DIR="$(dirname "$0")/tls-backup"

SECRETS=(
    "infrastructure/keycloak-auth-tls"
    "ocm-wstack/demo-tenant-ocm-tls"
    "pcm-cloud/demo-tenant-pcm-tls"
)

for ENTRY in "${SECRETS[@]}"; do
    NAMESPACE="${ENTRY%%/*}"
    SECRET="${ENTRY#*/}"

    DIR="$BACKUP_DIR/$NAMESPACE"
    FILE="$DIR/$SECRET.json"

    if [[ -s "$FILE" ]]; then

        # Restore
        if ! kubectl get namespace "$NAMESPACE" >/dev/null 2>&1; then
            kubectl create namespace "$NAMESPACE"
        fi

        if [[ -z "$(kubectl get secret "$SECRET" \
            -n "$NAMESPACE" --ignore-not-found -o name)" ]]; then

            kubectl create -f "$FILE"
            echo "[RESTORE] $ENTRY"
        else
            echo "[SKIP] Secret already exists: $ENTRY"
        fi

    else

        # Backup
        mkdir -p "$DIR"

        if kubectl get secret "$SECRET" \
            -n "$NAMESPACE" -o json > "$FILE.tmp"; then

            jq '{
                apiVersion,
                kind,
                metadata: {
                    name: .metadata.name,
                    namespace: .metadata.namespace
                },
                type,
                data
            }' "$FILE.tmp" > "$FILE.new"

            mv "$FILE.new" "$FILE"
            rm -f "$FILE.tmp"

            echo "[BACKUP] $ENTRY"
        else
            rm -f "$FILE.tmp"
            echo "[SKIP] Secret not available: $ENTRY"
        fi

    fi
done