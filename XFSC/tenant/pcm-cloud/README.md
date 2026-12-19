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

## Optional Web UI Basic Auth (Envoy Gateway)

Enable per tenant:

```yaml
webUI:
  enabled: true
  basicAuth:
    enabled: true
    username: proxy
    existingSecret: ''
```

This attaches an Envoy Gateway SecurityPolicy **only** to the existing
`<tenant>-pcm-web-ui` HTTPRoute. The more-specific account/holder routes
keep their existing JWT and fail-closed ExtAuth policies, and retain their
Bearer Authorization header. This is intentionally not a second factor on
JWT API calls. Do not enable proxy-side NGINX Basic Auth as well.
Unmatched URLs handled by the Web UI catch-all are also subject to Basic Auth.
Other HTTPRoutes (including any manually created overlapping routes) are not
covered by this policy. The listener already uses HTTPS.

For direct Helm installs, the default creates `<tenant>-pcm-web-ui-basic-auth`
(with the usual fullname override rules) in the release namespace with a random
40-character password. Existing Secret data is reused on live Helm upgrades.
The Helm identity needs permission to get Secrets. Secret contents include
username, password and .htpasswd. Envoy Gateway supports the {SHA} format only;
the generated password has high entropy to compensate for the unsalted SHA-1
format. Do not use weak passwords. Protect the Secret and Helm release history
with appropriate RBAC and encryption at rest. Disabling Basic Auth or uninstalling
normally removes the Helm-managed Secret; enabling again generates a fresh
password.

### Argo CD / GitOps

Secret generation is entirely implemented by the Helm chart. No separate
provisioning script is needed for direct Helm installation or upgrade.

Argo CD renders Helm templates without live Kubernetes lookup. Automatic random
generation in that mode produces different desired Secret data on repeated
renders, so do not use the generated-Secret mode with continuous GitOps sync
unless the Secret data is managed separately by the deployment platform.
If a stable Secret is already provided by your platform, you may reference it:

```yaml
webUI:
  enabled: true
  basicAuth:
    enabled: true
    existingSecret: demo-tenant-pcm-web-ui-basic-auth-external
```

This optional existingSecret mode does not generate a Secret. The referenced
Secret must already exist in the release namespace and contain a .htpasswd key
in Envoy's {SHA} format. The username setting is ignored in this mode. This
chart neither creates nor deletes the external Secret.

### Retrieve credentials and test

For the default Helm-managed example:

```sh
kubectl -n pcm-cloud get secret demo-tenant-pcm-web-ui-basic-auth \
  -o jsonpath='{.data.username}' | base64 -d; echo
kubectl -n pcm-cloud get secret demo-tenant-pcm-web-ui-basic-auth \
  -o jsonpath='{.data.password}' | base64 -d; echo
curl -i https://wallet.demo-tenant.domain.com/
curl -i -u proxy https://wallet.demo-tenant.domain.com/
kubectl -n pcm-cloud get securitypolicy demo-tenant-pcm-web-ui-basic-auth -o yaml
```

Use the external Secret name instead when configured. Without Basic credentials,
expect 401 for a UI route; with valid Basic credentials, the request reaches the
UI backend. Verify that API requests with Bearer credentials still work and that
Basic credentials alone cannot access the JWT-protected APIs. Check SecurityPolicy
status (Accepted) and references before considering the UI protected.
Never send Basic credentials over plain HTTP. Use a valid TLS certificate.

Rendering tests: `bash tests/render-basic-auth.sh` (Helm and Python/PyYAML).
