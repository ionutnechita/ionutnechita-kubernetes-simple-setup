{{/*
Common labels
*/}}
{{- define "jenkins.labels" -}}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version | replace "+" "_" }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
URL prefix Jenkins is served under, without a trailing slash; empty when
Jenkins is served at the root.
*/}}
{{- define "jenkins.prefix" -}}
{{- .Values.controller.prefix | default "" | trimSuffix "/" -}}
{{- end }}
