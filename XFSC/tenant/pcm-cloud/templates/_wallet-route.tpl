{{- define "xfsc-tenant-gateway.walletRoute" -}}
{{- $root := .root -}}
{{- $name := printf "%s-%s" (include "xfsc-tenant-gateway.fullname" $root | trunc 48 | trimSuffix "-") .suffix -}}
{{- $holder := eq .suffix "holder" -}}
{{- $routes := list -}}

{{- range .routes -}}
  {{- if or (not (hasKey . "enabled")) .enabled -}}
    {{- $routes = append $routes . -}}
  {{- end -}}
{{- end -}}

{{- if $routes }}
{{- $auth := $root.Values.walletJWT.extAuth }}

{{- if not $auth.enabled }}
  {{- fail "Wallet routes require walletJWT.extAuth.enabled" }}
{{- end }}

{{- if not $auth.filterOrderConfigured }}
  {{- fail "Configure shared EnvoyProxy filter order before enabling wallet routes" }}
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

    {{- if and $holder (eq .name "presentations-fulfill") (not $root.Values.walletJWT.presentationOwnershipVerified) }}
      {{- fail "Presentation fulfillment requires backend ownership enforcement" }}
    {{- end }}

    - name: {{ .name }}
      matches:
        - path:
            type: {{ .pathType | default "Exact" }}
            value: {{ required "wallet route path required" .path | quote }}
          {{- if $holder }}
          method: {{ required "holder method required" .method | quote }}
          {{- else }}
          {{- with .method }}
          method: {{ . | quote }}
          {{- end }}
          {{- end }}

      filters:
        - type: RequestHeaderModifier
          requestHeaderModifier:
            set:
              - name: X-Tenant-ID
                value: {{ include "xfsc-tenant-gateway.tenantId" $root | quote }}

      {{- if and (not $holder) (or .targetPath .targetPathTemplate) }}

        {{- $target := .targetPath | default "" }}
        {{- if .targetPathTemplate }}
          {{- $target = replace "{tenant}" (include "xfsc-tenant-gateway.tenantId" $root) .targetPathTemplate }}
        {{- end }}

        - type: URLRewrite
          urlRewrite:
            path:
              {{- if eq (.pathType | default "Exact") "PathPrefix" }}
              type: ReplacePrefixMatch
              replacePrefixMatch: {{ $target | quote }}
              {{- else }}
              type: ReplaceFullPath
              replaceFullPath: {{ $target | quote }}
              {{- end }}
      {{- end }}

      backendRefs:
        {{- if $holder }}
        - name: {{ required "walletProxy.name required" $root.Values.walletProxy.name | quote }}
          port: {{ required "walletProxy.port required" $root.Values.walletProxy.port }}
          {{- with $root.Values.walletProxy.namespace }}
          namespace: {{ . | quote }}
          {{- end }}
        {{- else }}
        - name: {{ required "wallet backend name required" .backend.name | quote }}
          port: {{ required "wallet backend port required" .backend.port }}
          {{- with .backend.namespace }}
          namespace: {{ . | quote }}
          {{- end }}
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
        issuer: {{ include "xfsc-tenant-gateway.walletIssuer" $root | quote }}
        audiences:
          {{- toYaml (required "walletJWT.audiences required" $root.Values.walletJWT.audiences) | nindent 10 }}
        remoteJWKS:
          uri: {{ include "xfsc-tenant-gateway.walletJWKS" $root | quote }}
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

{{- end -}}
{{- end -}}
