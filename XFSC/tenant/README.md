# Tenant gateway charts

Pass the tenant ID explicitly to both releases. Run from this directory:

```sh
TENANT_ID=customer-a
helm upgrade --install "$TENANT_ID" ./ocm-wstack -n ocm-wstack -f values/tenant-ocm-wstack-values.yaml --set-string tenant.id="$TENANT_ID"
helm upgrade --install "$TENANT_ID" ./pcm-cloud -n pcm-cloud -f values/tenant-pcm-cloud-values.yaml --set-string tenant.id="$TENANT_ID"
```

Configure tenant.domain and walletJWT.keycloakBaseURL for your environment. The tenant ID is required; empty group defaults to tenant.id, empty subdomain derives from tenant.id, and empty OpenBao transit mount defaults to tenant.namespace/tenant.id. Explicit overrides remain supported. Empty walletJWT.issuer derives from keycloakBaseURL/realms/tenant.id; empty jwksURI derives from the effective issuer. Namespace and groupid remain independent infrastructure settings.

Shared Gateway must allow ListenerSets from both namespaces. TLS secrets are local. PCM references OCM services across namespaces; manage the required ReferenceGrant centrally outside these tenant charts in ocm-wstack. Remove old Web UI exposure resources via their owning release, not the workload. Verify TLS readiness before switching. UI WALLET_API_URL=/api. Verify UI service name and port.

Verify OpenBao service account and role, JWT audience, private backend access, and actual Envoy filter order JWT -> ext_authz -> Lua. Presentation fulfillment remains disabled; no JSON body injection added.

Validate with helm lint and helm template using the same values and --set-string tenant.id as above.
