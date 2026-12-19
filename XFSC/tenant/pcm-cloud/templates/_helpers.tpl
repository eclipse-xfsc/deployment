{{- define "xfsc-tenant-gateway.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "xfsc-tenant-gateway.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 43 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-pcm" (include "xfsc-tenant-gateway.tenantId" . | lower | replace "_" "-" | trunc 40 | trimSuffix "-") }}
{{- end }}
{{- end }}

{{- define "xfsc-tenant-gateway.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | quote }}
app.kubernetes.io/name: {{ include "xfsc-tenant-gateway.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "xfsc-tenant-gateway.tenantId" -}}
{{- required "tenant.id is required" .Values.tenant.id -}}
{{- end }}

{{- define "xfsc-tenant-gateway.namespace" -}}
{{- required "tenant.namespace is required" .Values.tenant.namespace -}}
{{- end }}

{{- define "xfsc-tenant-gateway.subdomain" -}}
{{- if .Values.tenant.subdomain -}}
{{- .Values.tenant.subdomain | lower | replace "_" "-" -}}
{{- else -}}
{{- include "xfsc-tenant-gateway.tenantId" . | lower | replace "_" "-" -}}
{{- end -}}
{{- end }}

{{- define "xfsc-tenant-gateway.hostname" -}}
{{- $domain := required "tenant.domain is required" .Values.tenant.domain -}}
{{- printf "wallet.%s.%s" (include "xfsc-tenant-gateway.subdomain" .) $domain -}}
{{- end }}

{{- define "xfsc-tenant-gateway.uri" -}}
{{- $domain := required "tenant.domain is required" .Values.tenant.domain -}}
{{- printf "https://wallet.%s.%s" (include "xfsc-tenant-gateway.subdomain" .) $domain -}}
{{- end }}

{{- define "xfsc-tenant-gateway.did" -}}
{{- printf "did:web:%s" (include "xfsc-tenant-gateway.hostname" .) -}}
{{- end }}

{{- define "xfsc-tenant-gateway.issuerkid" -}}
{{- printf "did:web:%s#%s" (include "xfsc-tenant-gateway.hostname" .) .Values.tenant.key -}}
{{- end }}

{{- define "xfsc-tenant-gateway.tlsSecretName" -}}
{{- if .Values.certificate.secretName -}}
{{- .Values.certificate.secretName -}}
{{- else -}}
{{- printf "%s-tls" (include "xfsc-tenant-gateway.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end }}

{{/*
Expand the name of the chart.
*/}}
{{- define "tenant.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "tenant.fullname" -}}
{{- include "xfsc-tenant-gateway.fullname" . -}}
{{- end }}

{{/*
Common chart label.
*/}}
{{- define "tenant.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels.
*/}}
{{- define "tenant.labels" -}}
helm.sh/chart: {{ include "tenant.chart" . }}
{{ include "tenant.selectorLabels" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels.
*/}}
{{- define "tenant.selectorLabels" -}}
app.kubernetes.io/name: {{ include "tenant.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "xfsc-tenant-gateway.group" -}}
{{- default (include "xfsc-tenant-gateway.tenantId" .) .Values.tenant.group -}}
{{- end -}}

{{- define "xfsc-tenant-gateway.walletIssuer" -}}
{{- if .Values.walletJWT.issuer -}}
{{- .Values.walletJWT.issuer -}}
{{- else -}}
{{- printf "%s/realms/%s" (required "walletJWT.keycloakBaseURL required when issuer is empty" .Values.walletJWT.keycloakBaseURL | trimSuffix "/") (include "xfsc-tenant-gateway.tenantId" .) -}}
{{- end -}}
{{- end -}}

{{- define "xfsc-tenant-gateway.walletJWKS" -}}
{{- default (printf "%s/protocol/openid-connect/certs" (include "xfsc-tenant-gateway.walletIssuer" . | trimSuffix "/")) .Values.walletJWT.jwksURI -}}
{{- end -}}

{{- define "xfsc-tenant-gateway.webUIBasicAuthSecret" -}}
{{- default (printf "%s-web-ui-basic-auth" (include "xfsc-tenant-gateway.fullname" .)) .Values.webUI.basicAuth.existingSecret -}}
{{- end -}}

{{/*
Envoy's basic_auth filter accepts {SHA} followed by base64 of the raw SHA-1
digest. Helm sha1sum returns hex, so convert the hex nibbles directly to
base64 sextets. Do not base64-encode the hexadecimal string.
*/}}
{{- define "xfsc-tenant-gateway.sha1Base64" -}}
{{- $hex := sha1sum . -}}
{{- $alphabet := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/" -}}
{{- $digits := dict -}}
{{- range $i, $digit := splitList "" "0123456789abcdef" -}}
  {{- $_ := set $digits $digit $i -}}
{{- end -}}
{{- $result := "" -}}
{{- range $i := untilStep 0 39 3 -}}
  {{- $a := index $digits (substr $i (int (add $i 1)) $hex) -}}
  {{- $b := index $digits (substr (int (add $i 1)) (int (add $i 2)) $hex) -}}
  {{- $c := index $digits (substr (int (add $i 2)) (int (add $i 3)) $hex) -}}
  {{- $left := int (add (mul $a 4) (div $b 4)) -}}
  {{- $right := int (add (mul (mod $b 4) 16) $c) -}}
  {{- $result = printf "%s%s%s" $result (substr $left (int (add $left 1)) $alphabet) (substr $right (int (add $right 1)) $alphabet) -}}
{{- end -}}
{{- $last := int (mul (index $digits (substr 39 40 $hex)) 4) -}}
{{- printf "%s%s=" $result (substr $last (int (add $last 1)) $alphabet) -}}
{{- end -}}
