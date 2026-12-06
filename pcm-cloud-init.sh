
#!/usr/bin/env bash

source ./variables.sh "$@"

INSTALL_OCM_WSTACK="${INSTALL_OCM_WSTACK:-false}"

# Optional OCM WStack installation

if [ "$INSTALL_OCM_WSTACK" = "true" ]; then
  echo "######################### Install OCM WStack"

  source ./ocm-wstack-init.sh "$@" || exit $?
else
  echo "######################### Skip OCM WStack"
fi

# NATS configuration

NATS_NAMESPACE="${NATS_NAMESPACE:-infrastructure}"
NATS_SERVICE="${NATS_SERVICE:-nats}"
NATS_LOCAL_PORT="${NATS_LOCAL_PORT:-14222}"
NATS_REMOTE_PORT="${NATS_REMOTE_PORT:-4222}"
NATS_TIMEOUT="${NATS_TIMEOUT:-30s}"

NATS_URL="nats://127.0.0.1:${NATS_LOCAL_PORT}"
WALLET_URL="https://wallet.${TENANT}.${DOMAIN}"
KEYCLOAK_URL="https://auth.${DOMAIN}"

# Check required CLI tools

for cmd in kubectl helm nats jq; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "ERROR: Required command not found: ${cmd}" >&2
    exit 1
  fi
done

# Port-forward cleanup

NATS_PID=""
NATS_LOG="$(mktemp)"

cleanup() {
  if [ -n "$NATS_PID" ]; then
    kill "$NATS_PID" 2>/dev/null || true
    wait "$NATS_PID" 2>/dev/null || true
    NATS_PID=""
  fi

  rm -f "$NATS_LOG"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Start NATS port-forward

echo "######################### Start NATS port-forward"

kubectl port-forward \
  -n "$NATS_NAMESPACE" \
  "svc/${NATS_SERVICE}" \
  "${NATS_LOCAL_PORT}:${NATS_REMOTE_PORT}" \
  --address 127.0.0.1 \
  >"$NATS_LOG" 2>&1 &

NATS_PID=$!

echo "Waiting for NATS port-forward..."

NATS_READY=false

for ((i=0; i<30; i++)); do
  if ! kill -0 "$NATS_PID" 2>/dev/null; then
    echo "ERROR: NATS port-forward terminated" >&2
    cat "$NATS_LOG" >&2
    exit 1
  fi

  if grep -q \
    "Forwarding from 127.0.0.1:${NATS_LOCAL_PORT}" \
    "$NATS_LOG"; then

    NATS_READY=true
    break
  fi

  sleep 1
done

if [ "$NATS_READY" != "true" ]; then
  echo "ERROR: NATS port-forward timeout" >&2
  cat "$NATS_LOG" >&2
  exit 1
fi

echo "NATS available at ${NATS_URL}"

# Send identity management requests

send_identity_request() {
  local subject="$1"
  local payload="$2"
  local response

  echo "Sending request: ${subject}"

  if ! response="$(
    nats --server "$NATS_URL" request \
      "$subject" \
      "$payload" \
      --timeout="$NATS_TIMEOUT" \
      --raw
  )"; then
    echo "ERROR: NATS request failed: ${subject}" >&2
    return 1
  fi

  printf '%s\n' "$response" | jq .

  if ! printf '%s\n' "$response" | jq -e '
    type == "object"
    and has("error")
    and .error == null
  ' >/dev/null; then
    echo "ERROR: Identity provisioning failed: ${subject}" >&2
    return 1
  fi
}

# Create Keycloak realm

echo "######################### Create tenant realm"

REALM_PAYLOAD="$(
  jq -n \
    --arg tenant "$TENANT" \
    --arg request "realm-create-$(date +%s)-$$" \
    '{
      tenant_id: $tenant,
      request_id: $request,
      enabled: true,
      registrationAllowed: true
    }'
)"

send_identity_request \
  "tenant.management.identity.create" \
  "$REALM_PAYLOAD"

# Create wallet OIDC client

echo "######################### Create wallet client"

WALLET_PAYLOAD="$(
  jq -n \
    --arg tenant "$TENANT" \
    --arg request "wallet-create-$(date +%s)-$$" \
    --arg redirect "${WALLET_URL}/*" \
    '{
      tenant_id: $tenant,
      request_id: $request,
      appId: "wallet-web",
      name: "Wallet",
      client: {
        type: "public"
      },
      authorization: {
        grantTypes: ["authorization_code"],
        redirectUris: [$redirect],
        pkceRequired: true,
        pkceMethod: "S256"
      }
    }'
)"

send_identity_request \
  "tenant.management.identity.app.create" \
  "$WALLET_PAYLOAD"

# Stop NATS port-forward

echo "######################### Stop NATS port-forward"

cleanup

# Print identity configuration

echo "######################### Identity configuration"

echo "Realm:        ${TENANT}"
echo "Client ID:    wallet"
echo "Client Type:  public"
echo "PKCE:         S256"
echo "Wallet URL:   ${WALLET_URL}"
echo "Redirect URI: ${WALLET_URL}/callback"
echo "Issuer:       ${KEYCLOAK_URL}/realms/${TENANT}"
echo "Discovery:    ${KEYCLOAK_URL}/realms/${TENANT}/.well-known/openid-configuration"

# Install PCM Cloud namespace

echo "######################### Install PCM Cloud namespace"

helm install -n security $TENANT-namespace \
  INFRA/app-management/app-namespace \
  -f XFSC/tenant/values/namespaces/$TENANT.yaml

# Install PCM Cloud ApplicationSet

echo "######################### Install PCM Cloud"

helm install -n $TENANT pcm-cloud \
  XFSC/Applicationsets/chart \
  -f XFSC/Applicationsets/values/07_pcm-cloud-values.yaml \
  --set-string domain="$DOMAIN" \
  --set-string tenantId="$TENANT"\
  --set-string namespace="$TENANT"\
  --set-string project.name="$TENANT"\
  --set-string name="$TENANT"

# Wait for ApplicationSet

echo "######################### Wait for PCM Cloud"

./check-applicationset.sh $TENANT argocd

helm install $TENANT xfsc/tenant/pcm-cloud -f xfsc/tenant/values/tenant-pcm-cloud-values.yaml --set tenant.domain="$DOMAIN" --set tenant.id="$TENANT" --set walletJWT.keycloakBaseURL="https://auth.$DOMAIN" -n $TENANT


echo "######################### PCM Cloud installation completed"

echo "Wallet: ${WALLET_URL}"
echo "Issuer: ${KEYCLOAK_URL}/realms/${TENANT}"