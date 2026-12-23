{{/* Chart-local aliases wrapping arieotech.* helpers. */}}
{{- define "valkey.name" -}}{{ include "arieotech.name" . }}{{- end }}
{{- define "valkey.fullname" -}}{{ include "arieotech.fullname" . }}{{- end }}

{{- define "valkey.labels" -}}
{{ include "arieotech.labels" . }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{- define "valkey.annotations" -}}
{{- with .Values.commonAnnotations }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{- define "valkey.selectorLabels" -}}{{ include "arieotech.selectorLabels" . }}{{- end }}

{{/* Labels with a component. Usage: include "valkey.componentLabels" (list . "valkey") */}}
{{- define "valkey.componentLabels" -}}
{{ include "valkey.labels" (index . 0) }}
app.kubernetes.io/component: {{ index . 1 }}
{{- end }}

{{- define "valkey.componentSelectorLabels" -}}
{{ include "valkey.selectorLabels" (index . 0) }}
app.kubernetes.io/component: {{ index . 1 }}
{{- end }}

{{- define "valkey.replication" -}}
{{- if eq .Values.architecture "replication" }}true{{- end }}
{{- end }}

{{/* Resource names */}}
{{- define "valkey.headless" -}}{{ include "valkey.fullname" . }}-headless{{- end }}
{{- define "valkey.sentinelName" -}}{{ include "valkey.fullname" . | trunc 54 | trimSuffix "-" }}-sentinel{{- end }}
{{- define "valkey.sentinelHeadless" -}}{{ include "valkey.sentinelName" . }}-headless{{- end }}
{{- define "valkey.secretName" -}}{{ default (include "valkey.fullname" .) .Values.auth.existingSecret }}{{- end }}
{{- define "valkey.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}{{ default (include "valkey.fullname" .) .Values.serviceAccount.name }}{{- else }}{{ default "default" .Values.serviceAccount.name }}{{- end }}
{{- end }}
{{- define "valkey.tlsSecretName" -}}
{{- if .Values.tls.certManager.enabled }}{{ include "valkey.fullname" . }}-tls{{- else }}{{ .Values.tls.existingSecret }}{{- end }}
{{- end }}
{{- define "valkey.clientLabel" -}}{{ include "valkey.fullname" . }}-client{{- end }}
{{- define "valkey.roleLabel" -}}valkey.arieotech.io/role{{- end }}

{{/* FQDN suffix of the namespace, e.g. ns.svc.cluster.local */}}
{{- define "valkey.nsDomain" -}}{{ .Release.Namespace }}.svc.{{ .Values.clusterDomain }}{{- end }}

{{/* Image reference with global registry override. Usage: include "valkey.image" (list $ .Values.image) */}}
{{- define "valkey.image" -}}
{{- $root := index . 0 -}}
{{- $img := deepCopy (index . 1) -}}
{{- if $root.Values.global.imageRegistry }}{{- $_ := set $img "registry" $root.Values.global.imageRegistry }}{{- end -}}
{{ include "arieotech.image" $img }}
{{- end }}

{{- define "valkey.testImage" -}}
{{- $t := .Values.tests.image -}}
{{- $img := dict "registry" (default .Values.image.registry $t.registry) "repository" (default .Values.image.repository $t.repository) "tag" (default .Values.image.tag $t.tag) "digest" (ternary $t.digest .Values.image.digest (not (empty $t.repository))) -}}
{{ include "valkey.image" (list . $img) }}
{{- end }}

{{- define "valkey.imagePullSecrets" -}}
{{- $secrets := concat (default list .Values.global.imagePullSecrets) -}}
{{- if $secrets }}
imagePullSecrets:
{{- range $secrets }}
{{- if kindIs "string" . }}
  - name: {{ . }}
{{- else }}
  - name: {{ .name }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}

{{- define "valkey.dpdpAnnotations" -}}
{{- if and .Values.dpdp.dataResidency.enabled .Values.dpdp.dataResidency.region }}
arieotech.com/data-residency: {{ .Values.dpdp.dataResidency.region | quote }}
{{- end }}
{{- end }}

{{/* Pod scheduling defaults. Usage: include "valkey.scheduling" (list $ $component $values) */}}
{{- define "valkey.scheduling" -}}
{{- $root := index . 0 -}}
{{- $component := index . 1 -}}
{{- $v := index . 2 -}}
{{- with $v.nodeSelector }}
nodeSelector:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- with $v.tolerations }}
tolerations:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- with $v.priorityClassName }}
priorityClassName: {{ . }}
{{- end }}
affinity:
{{- if $v.affinity }}
  {{- toYaml $v.affinity | nindent 2 }}
{{- else }}
  podAntiAffinity:
    preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 100
        podAffinityTerm:
          topologyKey: kubernetes.io/hostname
          labelSelector:
            matchLabels:
              {{- include "valkey.componentSelectorLabels" (list $root $component) | nindent 14 }}
{{- end }}
topologySpreadConstraints:
{{- if $v.topologySpreadConstraints }}
  {{- toYaml $v.topologySpreadConstraints | nindent 2 }}
{{- else }}
  - maxSkew: 1
    topologyKey: topology.kubernetes.io/zone
    whenUnsatisfiable: ScheduleAnyway
    labelSelector:
      matchLabels:
        {{- include "valkey.componentSelectorLabels" (list $root $component) | nindent 8 }}
{{- end }}
{{- end }}

{{/* TLS volume (data, sentinel and test pods). */}}
{{- define "valkey.tlsVolume" -}}
{{- if .Values.tls.enabled }}
- name: tls
  secret:
    secretName: {{ include "valkey.tlsSecretName" . }}
    defaultMode: 0440
{{- end }}
{{- end }}

{{- define "valkey.tlsVolumeMount" -}}
{{- if .Values.tls.enabled }}
- name: tls
  mountPath: /tls
  readOnly: true
{{- end }}
{{- end }}

{{/* Environment shared by every container that runs the chart scripts. */}}
{{- define "valkey.scriptEnv" -}}
- name: POD_NAME
  valueFrom:
    fieldRef:
      fieldPath: metadata.name
- name: POD_IP
  valueFrom:
    fieldRef:
      fieldPath: status.podIP
- name: POD_NAMESPACE
  valueFrom:
    fieldRef:
      fieldPath: metadata.namespace
- name: VALKEY_TLS
  value: {{ ternary "1" "0" .Values.tls.enabled | quote }}
- name: VALKEY_TLS_AUTH_CLIENTS
  value: {{ ternary "1" "0" .Values.tls.authClients | quote }}
- name: VALKEY_PORT
  value: {{ .Values.valkey.port | quote }}
- name: SENTINEL_PORT
  value: {{ .Values.sentinel.port | quote }}
- name: SENTINEL_MASTER_SET
  value: {{ .Values.sentinel.masterSet | quote }}
- name: SENTINEL_REPLICAS
  value: {{ .Values.sentinel.replicas | quote }}
- name: VALKEY_REPLICAS
  value: {{ .Values.valkey.replicas | quote }}
- name: VALKEY_STS
  value: {{ include "valkey.fullname" . | quote }}
- name: VALKEY_HEADLESS
  value: "{{ include "valkey.headless" . }}.{{ include "valkey.nsDomain" . }}"
- name: SENTINEL_STS
  value: {{ include "valkey.sentinelName" . | quote }}
- name: SENTINEL_HEADLESS
  value: "{{ include "valkey.sentinelHeadless" . }}.{{ include "valkey.nsDomain" . }}"
- name: SENTINEL_SERVICE
  value: "{{ include "valkey.sentinelName" . }}.{{ include "valkey.nsDomain" . }}"
{{- end }}

{{/* Secret-backed password env vars. Usage: include "valkey.passwordEnv" (list $ "defaultPassword" "VALKEY_DEFAULT_PASSWORD") */}}
{{- define "valkey.passwordEnv" -}}
{{- $root := index . 0 -}}
- name: {{ index . 2 }}
  valueFrom:
    secretKeyRef:
      name: {{ include "valkey.secretName" $root }}
      key: {{ index $root.Values.auth.secretKeys (index . 1) }}
{{- end }}

{{/* Common pod-level validation. Fails rendering with a clear message. */}}
{{- define "valkey.validate" -}}
{{- if and (include "valkey.replication" .) (lt (int .Values.valkey.replicas) 2) }}
{{- fail "architecture=replication needs valkey.replicas >= 2 (use architecture=standalone for a single pod)" }}
{{- end }}
{{- if and (include "valkey.replication" .) (gt (int .Values.sentinel.quorum) (int .Values.sentinel.replicas)) }}
{{- fail "sentinel.quorum cannot exceed sentinel.replicas" }}
{{- end }}
{{- if and .Values.tls.enabled (not .Values.tls.certManager.enabled) (not .Values.tls.existingSecret) }}
{{- fail "tls.enabled needs tls.existingSecret or tls.certManager.enabled" }}
{{- end }}
{{- if and .Values.tls.certManager.enabled (not .Values.tls.certManager.selfSigned) (not .Values.tls.certManager.issuerRef.name) }}
{{- fail "tls.certManager.enabled needs tls.certManager.issuerRef.name or tls.certManager.selfSigned" }}
{{- end }}
{{- if and (include "valkey.replication" .) (ge (int .Values.valkey.config.minReplicasToWrite) (int .Values.valkey.replicas)) }}
{{- fail "valkey.config.minReplicasToWrite must be lower than valkey.replicas (the primary is one of the pods)" }}
{{- end }}
{{- end }}

{{/* Test pod. Usage: include "valkey.testPod" (list $ "name" "script") */}}
{{- define "valkey.testPod" -}}
{{- $root := index . 0 -}}
{{- $name := index . 1 -}}
{{- $script := index . 2 -}}
apiVersion: v1
kind: Pod
metadata:
  name: {{ include "valkey.fullname" $root }}-test-{{ $name }}
  namespace: {{ $root.Release.Namespace }}
  labels:
    {{- include "valkey.componentLabels" (list $root "test") | nindent 4 }}
    {{- include "arieotech.istioAmbientLabels" $root | nindent 4 }}
  annotations:
    helm.sh/hook: test
    helm.sh/hook-delete-policy: before-hook-creation
spec:
  restartPolicy: Never
  automountServiceAccountToken: false
  enableServiceLinks: false
  {{- include "valkey.imagePullSecrets" $root | nindent 2 }}
  securityContext:
    {{- toYaml $root.Values.valkey.podSecurityContext | nindent 4 }}
  containers:
    - name: test
      image: {{ include "valkey.testImage" $root }}
      imagePullPolicy: {{ $root.Values.image.pullPolicy }}
      securityContext:
        {{- toYaml $root.Values.valkey.securityContext | nindent 8 }}
      command: ["sh", "-c"]
      args:
        - |
          set -eu
          . /scripts/lib.sh
          # app_cli HOST ARGS...: the application ("default") user.
          app_cli() {
            host="$1"; shift
            # shellcheck disable=SC2046
            VALKEYCLI_AUTH="$VALKEY_DEFAULT_PASSWORD" timeout 10 valkey-cli $(tls_args) -t 3 -h "$host" -p "$VALKEY_SERVICE_PORT" "$@" | tr -d '\r'
          }
          {{- $script | nindent 10 }}
      env:
        {{- include "valkey.scriptEnv" $root | nindent 8 }}
        - name: VALKEY_SERVICE
          value: "{{ include "valkey.fullname" $root }}.{{ include "valkey.nsDomain" $root }}"
        - name: VALKEY_READ_SERVICE
          value: "{{ include "valkey.fullname" $root }}-read.{{ include "valkey.nsDomain" $root }}"
        - name: VALKEY_SERVICE_PORT
          value: {{ $root.Values.valkey.service.port | quote }}
        {{- include "valkey.passwordEnv" (list $root "defaultPassword" "VALKEY_DEFAULT_PASSWORD") | nindent 8 }}
        {{- include "valkey.passwordEnv" (list $root "sentinelPassword" "VALKEY_SENTINEL_PASSWORD") | nindent 8 }}
        {{- include "valkey.passwordEnv" (list $root "sentinelNodePassword" "VALKEY_SENTINEL_NODE_PASSWORD") | nindent 8 }}
      resources:
        requests:
          cpu: 10m
          memory: 16Mi
        limits:
          cpu: 100m
          memory: 64Mi
      volumeMounts:
        - name: scripts
          mountPath: /scripts
          readOnly: true
        {{- include "valkey.tlsVolumeMount" $root | nindent 8 }}
  volumes:
    - name: scripts
      configMap:
        name: {{ include "valkey.fullname" $root }}-scripts
        defaultMode: 0555
    {{- include "valkey.tlsVolume" $root | nindent 4 }}
{{- end }}
