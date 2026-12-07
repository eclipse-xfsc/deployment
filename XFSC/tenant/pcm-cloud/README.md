# PCM tenant routing

Deploy in `pcm-cloud` with the tenant-specific values file and `--set-string tenant.id=<tenant>`.

Holder routes (`ocm_holder`) forward their original path and query to the shared `walletProxy` service (default `pcm-api-proxy:8080`). The proxy must already exist and implement the holder mappings. No Lua or EnvoyPatchPolicy is generated. Account routes (`pcm_cloud`) retain their own backends and optional URL rewrites.

```yaml
walletProxy:
  name: pcm-api-proxy
  port: 8080
  namespace: ""
ocm_holder:
  - name: credentials
    method: POST
    path: /api/credentials
    pathType: Exact
```

Holder entries no longer need `backend`, `targetPath` or `targetPathTemplate`. Remove these from external tenant values. The empty default route lists are retained so existing external values continue to control exposure. A nonempty proxy namespace requires a ReferenceGrant in that namespace.

JWT and fail-closed ExtAuth remain mandatory for wallet routes. Configure the shared EnvoyProxy with JWT before ExtAuth and set `walletJWT.extAuth.filterOrderConfigured: true`. Configure the issuer and audiences for the tenant. Restrict proxy ingress to the trusted Envoy dataplane; do not trust arbitrary client identity headers.

Presentation fulfillment must remain disabled until backend ownership enforcement and proxy support are verified. The current proxy design uses EU/DE; tenant region/country values do not change that mapping.

Migration: deploy and test the proxy first, then sync this chart with pruning to remove old Lua policies. Remove the central Lua patch and feature flags only after all tenants have migrated.
