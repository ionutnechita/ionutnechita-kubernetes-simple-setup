{{/*
Common labels
*/}}
{{- define "jenkins.labels" -}}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version | replace "+" "_" }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
URL prefix Jenkins is served under, with one leading and no trailing slash,
whichever way the value is written ("jenkins", "/jenkins/", "//jenkins");
empty when Jenkins is served at the root ("" or "/"). Jenkins takes the
prefix from JENKINS_OPTS, which is split at spaces, so a prefix with
whitespace in it is refused instead of rendered.
*/}}
{{- define "jenkins.prefix" -}}
{{- $prefix := .Values.controller.prefix | default "" | toString | trim -}}
{{- $prefix = regexReplaceAll "/+" $prefix "/" | trimAll "/" -}}
{{- if regexMatch "\\s" $prefix -}}
{{- fail (printf "controller.prefix must not contain whitespace, got %q" (toString .Values.controller.prefix)) -}}
{{- end -}}
{{- with $prefix -}}/{{ . }}{{- end -}}
{{- end }}
