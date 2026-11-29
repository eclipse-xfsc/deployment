{{- define "xfsc-tenant-gateway.walletRoute" -}}
{{- $root := .root -}}
{{- $name := printf "%s-%s" (include "xfsc-tenant-gateway.fullname" $root | trunc 48 | trimSuffix "-") .suffix -}}
{{- $routes := list -}}
{{- range .routes -}}
{{- if or (not (hasKey . "enabled")) .enabled -}}{{- $routes = append $routes . -}}{{- end -}}
{{- end -}}
{{- if $routes }}
{{- $holder := eq .suffix "holder" }}
{{- $auth := $root.Values.walletJWT.extAuth }}
{{- if not $auth.enabled }}{{- fail "Wallet routes require walletJWT.extAuth.enabled" }}{{- end }}
{{- if not $auth.filterOrderConfigured }}{{- fail "Configure shared EnvoyProxy filter order before enabling wallet routes" }}{{- end }}
{{- if and $holder (not $root.Values.walletJWT.holderLuaEnabled) }}
{{- fail "Set walletJWT.holderLuaEnabled=true after verifying Envoy Lua support" }}
{{- end }}
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: {{ $name }}
  labels:
    {{- include "xfsc-tenant-gateway.labels" $root | nindent 4 }}
  {{- with $root.Values.httpRoute.annotations }}
  annotations:
    {{- toYaml . | nindent 4 }}
  {{- end }}
spec:
  parentRefs:
    - group: gateway.networking.k8s.io
      kind: ListenerSet
      name: {{ include "xfsc-tenant-gateway.fullname" $root }}
      sectionName: {{ $root.Values.listenerSet.listenerName | default "https" | quote }}
  hostnames:
    - {{ include "xfsc-tenant-gateway.hostname" $root | quote }}
  rules:
  {{- range $routes }}
    - name: {{ .name }}
      matches:
        - path:
            type: {{ .pathType | default "Exact" }}
            value: {{ required "wallet route path required" .path | quote }}
          {{- with .method }}
          method: {{ . | quote }}
          {{- end }}
      filters:
        - type: RequestHeaderModifier
          requestHeaderModifier:
            set:
              - name: X-Tenant-ID
                value: {{ include "xfsc-tenant-gateway.tenantId" $root | quote }}
      {{- if and (not $holder) (or .targetPath .targetPathTemplate) }}
        - type: URLRewrite
          urlRewrite:
            path:
              {{- $target := .targetPath | default "" }}
              {{- if .targetPathTemplate }}{{- $target = replace "{tenant}" (include "xfsc-tenant-gateway.tenantId" $root) .targetPathTemplate }}{{- end }}
              {{- if eq (.pathType | default "Exact") "PathPrefix" }}
              type: ReplacePrefixMatch
              replacePrefixMatch: {{ $target | quote }}
              {{- else }}
              type: ReplaceFullPath
              replaceFullPath: {{ $target | quote }}
              {{- end }}
      {{- end }}
      backendRefs:
        - name: {{ required "wallet backend name required" .backend.name | quote }}
          port: {{ required "wallet backend port required" .backend.port }}
          {{- with .backend.namespace }}
          namespace: {{ . | quote }}
          {{- end }}
  {{- end }}
---
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: SecurityPolicy
metadata:
  name: {{ $name }}-jwt
spec:
  targetRefs:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
      name: {{ $name }}
  jwt:
    providers:
      - name: keycloak
        issuer: {{ required "walletJWT.issuer required" $root.Values.walletJWT.issuer | quote }}
        audiences:
          {{- toYaml (required "walletJWT.audiences required" $root.Values.walletJWT.audiences) | nindent 10 }}
        remoteJWKS:
          uri: {{ required "walletJWT.jwksURI required" $root.Values.walletJWT.jwksURI | quote }}
        claimToHeaders:
          - claim: sub
            header: X-Account-ID
  extAuth:
    failOpen: false
    timeout: {{ $auth.timeout | quote }}
    headersToExtAuth:
      - x-account-id
    contextExtensions:
      - name: tenant_id
        type: Value
        value: {{ include "xfsc-tenant-gateway.tenantId" $root | quote }}
    grpc:
      backendRefs:
        - name: {{ required "extAuth backend name required" $auth.backend.name | quote }}
          port: {{ required "extAuth backend port required" $auth.backend.port }}
          {{- with $auth.backend.namespace }}
          namespace: {{ . | quote }}
          {{- end }}
{{- if $holder }}
---
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyExtensionPolicy
metadata:
  name: {{ $name }}-mapping
spec:
  targetRefs:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
      name: {{ $name }}
  lua:
    - type: Inline
      inline: |
        local routes = {
          {{- range $routes }}
          {{- $target := required "holder targetPathTemplate required" .targetPathTemplate }}
          {{- $target = replace "{tenant}" (include "xfsc-tenant-gateway.tenantId" $root) $target }}
          {{- $target = replace "{region}" (required "tenant.region required" $root.Values.tenant.region) $target }}
          {{- $target = replace "{country}" (required "tenant.country required" $root.Values.tenant.country) $target }}
          {{- if and (eq .name "presentations-fulfill") (not $root.Values.walletJWT.presentationOwnershipVerified) }}
          {{- fail "Presentation fulfillment requires backend ownership enforcement; set walletJWT.presentationOwnershipVerified=true only after verification" }}
          {{- end }}
          { method = {{ required "holder method required" .method | quote }}, path = {{ .path | trimSuffix "/" | quote }}, prefix = {{ eq (.pathType | default "Exact") "PathPrefix" }}, target = {{ $target | quote }} },
          {{- end }}
        }
        local function segment(value)
          return value and value:match("^[A-Za-z0-9_-]+$") ~= nil
        end
        function envoy_on_request(handle)
          local h = handle:headers()
          local sub = h:get("x-account-id")
          if not segment(sub) then
            handle:respond({[":status"] = "401"}, "Missing or invalid subject")
            return
          end
          local path, query = h:get(":path"):match("^([^?]*)(.*)$")
          local method = h:get(":method")
          for _, r in ipairs(routes) do
            local suffix = nil
            if r.prefix and path:sub(1, #r.path + 1) == r.path .. "/" then
              suffix = path:sub(#r.path + 2)
            end
            if method == r.method and ((not r.prefix and path == r.path) or (r.prefix and segment(suffix))) then
              local target = r.target:gsub("{sub}", function() return sub end)
              target = target:gsub("{suffix}", function() return suffix or "" end)
              if target:find("[{}]") then
                handle:respond({[":status"] = "500"}, "Unresolved route mapping")
                return
              end
              h:replace(":path", target .. query)
              return
            end
          end
          handle:respond({[":status"] = "404"}, "Unknown holder route")
        end
{{- end }}
{{- end -}}
{{- end -}}
