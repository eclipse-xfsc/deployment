# Shared Envoy Gateway prerequisites

Use an Envoy Gateway version supporting SecurityPolicy.extAuth.contextExtensions, filterOrder and Lua. Merge into the existing shared EnvoyProxy (do not replace existing settings):

```yaml
spec:
  filterOrder:
    - name: envoy.filters.http.ext_authz
      after: envoy.filters.http.jwt_authn
    - name: envoy.filters.http.lua
      after: envoy.filters.http.ext_authz
```

Verify generated xDS ordering JWT -> ext_authz -> Lua -> router. Set walletJWT.extAuth.filterOrderConfigured=true only after configuring the shared proxy. Tenant ID sent to authorization via static contextExtensions. Account Service must read tenant_id from CheckRequest attributes context extensions (companion ZIP); no untrusted header fallback. HTTP routes set X-Tenant-ID for upstream. JWT sub becomes X-Account-ID. Configure issuer per tenant and require sub in issuer tokens. No shared secret. Keep backend ports private. Cross-namespace backend references require a ReferenceGrant in the destination namespace allowing HTTPRoute and SecurityPolicy from the tenant namespace to reference the account Service; configure namespace both in extAuth.backend and pcm_cloud route backends. Do not enable fulfillment until ownership and original binding key resolution are implemented. Retrieval still needs to consume authorized key headers. Accept/deny both currently need an active key. No JSON body rewrite.

Validation: helm template and server dry-run with installed CRDs; inspect Envoy config dump for filter ordering and verify rewritten path retains selected route. Test invalid token, missing account, spoofed tenant/key headers, unavailable auth, and cross-tenant access before deployment. Helm and live cluster not available in this build environment.
