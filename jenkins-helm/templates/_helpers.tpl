{{/*
Common labels
*/}}
{{- define "jenkins.labels" -}}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version | replace "+" "_" }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
URL prefix Jenkins is served under, with a leading and without a trailing
slash, whichever way the value is written ("jenkins", "/jenkins/"); empty
when Jenkins is served at the root ("" or "/").
*/}}
{{- define "jenkins.prefix" -}}
{{- $prefix := .Values.controller.prefix | default "" | toString | trimSuffix "/" -}}
{{- if and $prefix (not (hasPrefix "/" $prefix)) -}}
{{- $prefix = printf "/%s" $prefix -}}
{{- end -}}
{{- $prefix -}}
{{- end }}
