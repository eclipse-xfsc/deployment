# PCM API Proxy

Install once: `helm upgrade --install api-proxy ./api-proxy -n pcm-cloud --create-namespace`.
Point holder HTTPRoutes to `api-proxy:8080`. Keep JWT and ExtAuth; remove holder Lua policies with pruning. Remove central Lua patch only after all tenants migrate.

The proxy trusts Envoy-injected tenant/account and holder headers. Envoy must overwrite identity headers and ExtAuth must sanitize holder headers. Verify the NetworkPolicy namespace and pod labels against the actual Envoy dataplane; CNI must enforce NetworkPolicy. Protect backend services separately. Authorization bearer headers are stripped; other headers and bodies pass through unchanged. No JSON body transformation or presentation fulfillment is implemented. Storage region/country are shared settings, not tenant-specific. Resolver and backend DNS names are configurable. Health checks verify NGINX only, not backend availability. Access logs are disabled to avoid recording account IDs. Default image tag should be pinned to a verified digest for production.

## DNS resolver

By default (`resolver: ""`), the proxy uses the nameserver IP addresses from the pod's `/etc/resolv.conf`, populated by Kubernetes with `dnsPolicy: ClusterFirst`. This supports kube-dns, CoreDNS, and NodeLocal DNSCache without relying on DNS Service names, Helm lookup, Kubernetes API access, or additional RBAC. All listed IPv4 and IPv6 nameservers are supported; IPv6 addresses are bracketed for NGINX. The existing `ipv6=off` setting disables AAAA lookups for backends.

The startup shell writes `/tmp/resolver.conf` to the existing writable emptyDir and starts NGINX as PID 1. Startup fails explicitly if no usable nameserver is found. DNS servers are discovered at each pod start; restart pods if the configured DNS server addresses change.

For a manual override, set `resolver` to an NGINX-compatible, space-separated list of addresses or hostnames, e.g. `resolver: "10.96.0.10"`. Backend DNS names remain separately configurable; clusters using a custom DNS domain must adjust `backends`.

Check discovery with `kubectl logs -n pcm-cloud deployment/api-proxy -c nginx` and `kubectl exec -n pcm-cloud deployment/api-proxy -- cat /tmp/resolver.conf`.
