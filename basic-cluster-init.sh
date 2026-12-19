#!/usr/bin/env bash
source ./variables.sh "$@"

echo "######################### Install basic cluster"

echo "PROFILE=$PROFILE"
echo "DOMAIN=$DOMAIN"
echo "EXTERNAL_DNS_ENABLED=$([[ "$DISABLE_EXTERNAL_DNS" == "true" ]] && echo false || echo true)"
echo "CERT_MANAGER_ENABLED=$([[ "$DISABLE_CERT_MANAGER" == "true" ]] && echo false || echo true)"

kubectl create namespace observability

helm repo add otel https://open-telemetry.github.io/opentelemetry-helm-charts
helm repo add prom https://prometheus-community.github.io/helm-charts
helm repo add grafana https://grafana.github.io/helm-charts
helm repo add jaeger https://jaegertracing.github.io/helm-charts

helm dependency build INFRA/observability/opentelemtry
helm install -n observability observability INFRA/observability/opentelemtry

kubectl create namespace security

helm repo add openbao https://openbao.github.io/openbao-helm
helm dependency build INFRA/security/openbao
helm install -n security openbao INFRA/security/openbao

helm repo add eso https://charts.external-secrets.io
helm dependency build INFRA/security/eso
helm install -n security eso INFRA/security/eso

helm repo add kyverno https://kyverno.github.io/kyverno/
helm dependency build INFRA/security/kyverno
helm install -n security kyverno INFRA/security/kyverno

./argocd-bootstrap.sh

helm install -n security infrastructure-namespace \
  INFRA/app-management/app-namespace \
  -f INFRA/app-management/app-namespace-values/infra-values.yaml

helm dependency build INFRA/kubernetes-operator
helm install -n security kubernetes-operator INFRA/kubernetes-operator

STORAGE_CLASS=$(kubectl get storageclass -o jsonpath='{.items[?(@.metadata.annotations.storageclass\.kubernetes\.io/is-default-class=="true")].metadata.name}')

if [[ -z "$STORAGE_CLASS" ]]; then
  echo "ERROR: No default storage class found." >&2
  exit 1
fi

echo "STORAGE_CLASS=$STORAGE_CLASS"
# Default network exclusions
NETWORK_EXCLUDES=(
  "INFRA/network/bind9"
)

# External DNS
if [[ "$DISABLE_EXTERNAL_DNS" == "true" ]]; then
  echo "ExternalDNS disabled: excluding external-dns."
  NETWORK_EXCLUDES+=(
    "INFRA/network/external-dns"
  )
else
  kubectl create secret generic external-dns \
    -n infrastructure \
    --from-literal=token="$DNSTOKEN"
fi

# Cert Manager
if [[ "$DISABLE_CERT_MANAGER" == "true" ]]; then
  echo "Cert Manager disabled: excluding cert-manager and cluster-issuer."
  NETWORK_EXCLUDES+=(
    "INFRA/network/cert-manager"
    "INFRA/network/cluster-issuer"
  )
fi

# Build Helm arguments dynamically
NETWORK_ARGS=()

for i in "${!NETWORK_EXCLUDES[@]}"; do
  NETWORK_ARGS+=(
    --set-string "excludes[$i]=${NETWORK_EXCLUDES[$i]}"
  )
done

echo "Network ApplicationSet exclusions:"
printf '  - %s\n' "${NETWORK_EXCLUDES[@]}"

# Storage
helm install -n infrastructure storage \
  XFSC/Applicationsets/chart \
  -f XFSC/Applicationsets/values/03_storage-values.yaml \
  --set storageClass="$STORAGE_CLASS"

./check-applicationset.sh storage argocd

# Network
helm install -n infrastructure network \
  XFSC/Applicationsets/chart \
  -f XFSC/Applicationsets/values/04_network-values.yaml \
  --set storageClass="$STORAGE_CLASS" \
  --set profile="$PROFILE" \
  --set domain="$DOMAIN" \
  --set email="$EMAIL" \
  "${NETWORK_ARGS[@]}"

./check-applicationset.sh network argocd

# Core
helm install -n infrastructure core \
  XFSC/Applicationsets/chart \
  -f XFSC/Applicationsets/values/05_core-values.yaml \
  --set storageClass="$STORAGE_CLASS"

# Keycloak
helm dependency build INFRA/security/keycloak

helm install keycloak INFRA/security/keycloak \
  -n infrastructure \
  --set-string "keycloak.keycloak.hostname=https://auth.${DOMAIN}" \
  --set-string "domain=${DOMAIN}"

./check-applicationset.sh core argocd