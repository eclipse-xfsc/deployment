# Split tenant gateway charts

Install each chart in the namespace containing its backend services. The shared Gateway must permit ListenerSets from both namespaces. TLS secrets are local. No cross-namespace backend references are needed with the supplied values. If overriding backend namespaces, arrange ReferenceGrants separately.

```sh
helm upgrade --install demo-tenant ./ocm-wstack -n ocm-wstack -f ocm-wstack/values-demo.yaml
helm upgrade --install demo-tenant ./pcm-cloud -n pcm-cloud -f pcm-cloud/values-demo.yaml
```

Review existing releases before migration: do not leave the old combined tenant ListenerSet or the Web UI chart's ListenerSet/HTTPRoute active for the same hostname. Disable/remove those exposure resources via their owning releases (do not uninstall the Web UI workload). The Web UI chart in the supplied UI archive creates its exposure unconditionally; modify that chart to disable its ListenerSet, Certificate and HTTPRoute before switching. Plan a maintenance window. Set the UI WALLET_API_URL=/api. The default UI backend name is web-ui-web-ui-service (release web-ui); verify with kubectl get svc -n pcm-cloud.

OCM retains issuer registration and OpenBao bootstrap. The demo values reuse the existing ocm-wstack-resource-provisioner ServiceAccount; verify it exists and has the configured OpenBao role. PCM does not run issuer registration or issuer bootstrap; account key provisioning remains external. Existing crypto mount/header configuration is preserved. The registration credential endpoint was aligned with /api/issuance/credential; verify metadata against your issuer.

PCM demo values acknowledge JWT -> ext_authz -> Lua filter order; verify actual shared EnvoyProxy configuration before installing. Verify audience, Keycloak issuer, private backend access, and identity header overwrite. Lua path mapping is retained from the original chart; no JSON body injection was added. Presentation fulfillment remains disabled. No /accounts prefix or ESO compatibility routes.

Validation commands (Helm not available in creation environment):
```sh
helm lint ./ocm-wstack -f ocm-wstack/values-demo.yaml
helm lint ./pcm-cloud -f pcm-cloud/values-demo.yaml
helm template demo-tenant ./ocm-wstack -n ocm-wstack -f ocm-wstack/values-demo.yaml
helm template demo-tenant ./pcm-cloud -n pcm-cloud -f pcm-cloud/values-demo.yaml
kubectl get httproute,listenerset -A
```
