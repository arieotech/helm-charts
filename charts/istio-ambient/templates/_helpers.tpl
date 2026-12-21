{{/*
Chart-local aliases for the arieotech-lib helpers.
Istio resource names are fixed (istiod, ztunnel, istio-cni-node, ...) because the Istio
binaries and istioctl look them up by name, so there is no fullname helper here.
*/}}
{{- define "istio-ambient.name" -}}
{{- include "arieotech.name" . }}
{{- end }}

{{- define "istio-ambient.chart" -}}
{{- include "arieotech.chart" . }}
{{- end }}

{{/*
Common labels for every resource. Upstream's istio.labels set is kept
(app.kubernetes.io/part-of: istio) so Istio tooling recognises the resources.
*/}}
{{- define "istio-ambient.labels" -}}
helm.sh/chart: {{ include "istio-ambient.chart" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: istio
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{/* Per-component labels. Pass a dict: (dict "ctx" $ "component" "istiod") */}}
{{- define "istio-ambient.componentLabels" -}}
{{ include "istio-ambient.labels" .ctx }}
app.kubernetes.io/name: {{ .component }}
app.kubernetes.io/component: {{ .component }}
{{- end }}

{{/* Image reference: registry/repository@digest, or registry/repository:tag. */}}
{{- define "istio-ambient.image" -}}
{{- include "arieotech.image" . }}
{{- end }}

{{/* imagePullSecrets block, emitted only when set. */}}
{{- define "istio-ambient.imagePullSecrets" -}}
{{- with .Values.global.imagePullSecrets }}
imagePullSecrets:
{{- range . }}
  {{- if kindIs "string" . }}
  - name: {{ . }}
  {{- else }}
  - {{ toYaml . | nindent 4 | trim }}
  {{- end }}
{{- end }}
{{- end }}
{{- end }}

{{/* istiod service address used by ztunnel and proxies. */}}
{{- define "istio-ambient.istiodAddress" -}}
{{- printf "istiod.%s.svc:15012" .Release.Namespace }}
{{- end }}

{{/*
DPDP data-residency pod annotation, emitted only when enabled.
*/}}
{{- define "istio-ambient.dpdpAnnotations" -}}
{{- if and .Values.dpdp.dataResidency.enabled .Values.dpdp.dataResidency.region }}
dpdp.arieotech.com/data-residency-region: {{ .Values.dpdp.dataResidency.region | quote }}
{{- end }}
{{- end }}

{{/*
Mesh configuration (the "mesh" key of the istio ConfigMap).
Defaults match upstream's ambient profile; soc2.auditLogging adds JSON access logs;
.Values.meshConfig is merged on top, so any MeshConfig field can be overridden.
*/}}
{{- define "istio-ambient.meshConfig" -}}
{{- $mesh := dict
  "trustDomain" .Values.global.trustDomain
  "rootNamespace" .Release.Namespace
  "enablePrometheusMerge" true
  "defaultProviders" (dict "metrics" (list "prometheus"))
  "defaultConfig" (dict
    "discoveryAddress" (include "istio-ambient.istiodAddress" .)
    "image" (dict "imageType" .Values.global.variant)
    "proxyMetadata" (dict "ISTIO_META_ENABLE_HBONE" "true"))
  "serviceScopeConfigs" (list (dict
    "scope" "GLOBAL"
    "servicesSelector" (dict "matchExpressions" (list (dict "key" "istio.io/global" "operator" "In" "values" (list "true"))))))
-}}
{{- if .Values.soc2.auditLogging.enabled }}
{{- $_ := set $mesh "accessLogFile" "/dev/stdout" }}
{{- $_ := set $mesh "accessLogEncoding" "JSON" }}
{{- end }}
{{- $merged := mergeOverwrite $mesh (deepCopy .Values.meshConfig) }}
{{- toYaml $merged }}
{{- end }}

{{/*
The "values" key of the istio-sidecar-injector ConfigMap. istiod reads it when it
renders waypoint (and sidecar) proxies from the templates in files/injection/. The
layout must match upstream's chart values, since the templates reference
.Values.global.*, .Values.pilot.* and so on. Defaults are taken from the upstream
1.32.2 ambient profile render; chart values override the fields users need.
*/}}
{{- define "istio-ambient.injectorValues" -}}
{{- $proxy := dict
  "autoInject" "enabled"
  "clusterDomain" .Values.global.clusterDomain
  "componentLogLevel" .Values.sidecarInjector.proxy.componentLogLevel
  "excludeIPRanges" ""
  "excludeInboundPorts" ""
  "excludeOutboundPorts" ""
  "image" "proxyv2"
  "includeIPRanges" "*"
  "includeInboundPorts" "*"
  "includeOutboundPorts" ""
  "logLevel" .Values.sidecarInjector.proxy.logLevel
  "outlierLogPath" ""
  "privileged" false
  "readinessFailureThreshold" 4
  "readinessInitialDelaySeconds" 0
  "readinessPeriodSeconds" 15
  "resources" .Values.sidecarInjector.proxy.resources
  "seccompProfile" (dict)
  "startupProbe" (dict "enabled" true "failureThreshold" 600)
  "statusPort" 15020
  "tracer" "none"
-}}
{{- $pullSecrets := list }}
{{- range .Values.global.imagePullSecrets }}
{{- if kindIs "string" . }}
{{- $pullSecrets = append $pullSecrets . }}
{{- else }}
{{- $pullSecrets = append $pullSecrets .name }}
{{- end }}
{{- end }}
{{- $global := dict
  "caAddress" ""
  "caName" ""
  "certSigners" (list)
  "configCluster" false
  "configValidation" true
  "defaultPodDisruptionBudget" (dict "enabled" true)
  "defaultResources" (dict "requests" (dict "cpu" "10m"))
  "externalIstiod" false
  "hub" .Values.global.hub
  "imagePullPolicy" ""
  "imagePullSecrets" $pullSecrets
  "istioNamespace" .Release.Namespace
  "istiod" (dict "enableAnalysis" false)
  "logAsJson" .Values.soc2.auditLogging.enabled
  "logging" (dict "level" .Values.istiod.logLevel)
  "meshID" ""
  "meshNetworks" (dict)
  "mountMtlsCerts" false
  "multiCluster" (dict "clusterName" "")
  "nativeNftables" .Values.cni.nativeNftables
  "network" .Values.global.network
  "networkPolicy" (dict "enabled" false)
  "omitSidecarInjectorConfigMap" false
  "operatorManageWebhooks" false
  "pilotCertProvider" "istiod"
  "priorityClassName" ""
  "proxy" $proxy
  "proxy_init" (dict "forceApplyIptables" false "image" "proxyv2")
  "remotePilotAddress" ""
  "resourceScope" "all"
  "sds" (dict "token" (dict "aud" "istio-ca"))
  "sts" (dict "servicePort" 0)
  "tag" .Values.global.tag
  "trustBundleName" ""
  "variant" .Values.global.variant
  "waypoint" (dict
    "affinity" .Values.waypoint.affinity
    "nodeSelector" .Values.waypoint.nodeSelector
    "resources" .Values.waypoint.resources
    "tolerations" .Values.waypoint.tolerations
    "topologySpreadConstraints" .Values.waypoint.topologySpreadConstraints)
-}}
{{- $vals := dict
  "gateways" (dict "seccompProfile" (dict) "securityContext" (dict))
  "global" $global
  "pilot" (dict
    "cni" (dict "ambient" (dict "enabled" true) "enabled" false "provider" "default")
    "env" (dict "PILOT_ENABLE_AMBIENT" "true"))
  "revision" ""
  "sidecarInjectorWebhook" (dict
    "alwaysInjectSelector" (list)
    "defaultTemplates" (list)
    "enableNamespacesByDefault" false
    "injectedAnnotations" (dict)
    "neverInjectSelector" (list)
    "reinvocationPolicy" "Never"
    "revisionLabelPrecedence" "namespace"
    "rewriteAppHTTPProbe" true
    "templates" (dict))
-}}
{{- toPrettyJson $vals }}
{{- end }}

{{/*
NetworkPolicy egress rule(s) for the Kubernetes API server.
*/}}
{{- define "istio-ambient.apiServerEgress" -}}
{{- if .Values.networkPolicy.kubeApiServerCIDR }}
- to:
    - ipBlock:
        cidr: {{ .Values.networkPolicy.kubeApiServerCIDR }}
  ports:
    - port: 443
      protocol: TCP
    - port: 6443
      protocol: TCP
{{- else }}
## Port-only: HTTPS to any address on 443/6443. Set networkPolicy.kubeApiServerCIDR
## to pin the API server.
- ports:
    - port: 443
      protocol: TCP
    - port: 6443
      protocol: TCP
{{- end }}
{{- end }}
