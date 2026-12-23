{{- define "broker.name" -}}
{{- if contains .Chart.Name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "broker.selector" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "broker.labels" -}}
{{ include "broker.selector" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end -}}

{{- /* Same settings as customer/frpc.toml; test/chart.sh checks that they match. */ -}}
{{- define "broker.config" -}}
{{- $host := required "brokerHost is required: the broker address from Prime" .Values.brokerHost -}}
{{- $systems := list
  (dict "name" "jira" "host" .Values.systems.jira "port" 9001)
  (dict "name" "confluence" "host" .Values.systems.confluence "port" 9002)
  (dict "name" "github-api" "host" .Values.systems.githubApi "port" 9003)
  (dict "name" "github-clone" "host" .Values.systems.githubClone "port" 9004) -}}
{{- if not (or .Values.systems.jira .Values.systems.confluence .Values.systems.githubApi .Values.systems.githubClone) -}}
{{- fail "set at least one hostname under systems" -}}
{{- end -}}
# The broker can only reach the addresses listed in this file.
serverAddr = "{{ $host }}"
serverPort = 443
loginFailExit = false

auth.method = "token"
auth.tokenSource.type = "file"
auth.tokenSource.file.path = "/var/run/prime-broker/token"
auth.additionalScopes = ["HeartBeats", "NewWorkConns"]

transport.protocol = "wss"
transport.heartbeatInterval = 30
transport.tls.serverName = "{{ $host }}"
transport.tls.useSystemCa = true   # verify the hub's certificate; frp skips this by default
{{- range $systems }}
{{- if .host }}

[[proxies]]
name = "{{ .name }}"
type = "tcp"
localIP = "{{ .host }}"
localPort = 443
remotePort = {{ .port }}
{{- end }}
{{- end }}
{{- end -}}
