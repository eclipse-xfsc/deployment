# PCM API Proxy

Install once: `helm upgrade --install pcm-api-proxy ./pcm-api-proxy -n pcm-cloud --create-namespace`.
Point holder HTTPRoutes to `pcm-api-proxy:8080`. Keep JWT and ExtAuth; remove holder Lua policies with pruning. Remove central Lua patch only after all tenants migrate.

The proxy trusts Envoy-injected tenant/account and holder headers. Envoy must overwrite identity headers and ExtAuth must sanitize holder headers. Verify the NetworkPolicy namespace and pod labels against the actual Envoy dataplane; CNI must enforce NetworkPolicy. Protect backend services separately. Authorization bearer headers are stripped; other headers and bodies pass through unchanged. No JSON body transformation or presentation fulfillment is implemented. Storage region/country are shared settings, not tenant-specific. Resolver and backend DNS names are configurable. Health checks verify NGINX only, not backend availability. Access logs are disabled to avoid recording account IDs. Default image tag should be pinned to a verified digest for production.
