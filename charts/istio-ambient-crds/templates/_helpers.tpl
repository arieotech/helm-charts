{{/*
Standard labels for every CRD in this chart. These replace the static legacy labels
in the upstream file (app: istio-pilot, heritage: Tiller, ...), the same way the
upstream base chart does when it templates its CRDs.
*/}}
{{- define "istio-ambient-crds.labels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: istio
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{/*
Annotations for every CRD. helm.sh/resource-policy: keep stops `helm uninstall` from
deleting the CRD and, with it, every Istio resource of that kind in the cluster.
*/}}
{{- define "istio-ambient-crds.annotations" -}}
{{- if .Values.keepCRDs }}
helm.sh/resource-policy: keep
{{- end }}
{{- with .Values.commonAnnotations }}
{{ toYaml . }}
{{- end }}
{{- end }}
