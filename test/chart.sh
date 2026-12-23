#!/usr/bin/env bash
# Checks the Helm chart without a cluster. Needs Helm. UPDATE=1 regenerates customer/kubernetes/broker.yaml.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; CHART="$ROOT/customer/helm"; MANIFEST="$ROOT/customer/kubernetes/broker.yaml"
pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; echo "${2:-}"; exit 1; }
refused() { local out; if out=$(helm template prime-broker "$CHART" "${@:3}" 2>&1); then fail "$1" "rendered"; fi; case "$out" in *"$2"*) pass "$1" ;; *) fail "$1" "$out" ;; esac; }
ALL=(--set brokerHost=broker-acme.example.com --set systems.jira=jira.example.com --set systems.confluence=wiki.example.com
     --set systems.githubApi=api.github.com --set systems.githubClone=github.com)
render() { helm template prime-broker "$CHART" "$@"; }
config() { awk '/^  frpc.toml: \|/{f=1;next} /^---/{f=0} f' | sed 's/^    //'; }
norm() { sed -e 's/[[:space:]]*#.*$//' -e '/^[[:space:]]*$/d'; }

helm lint --strict "$CHART" "${ALL[@]}" >/dev/null || fail "chart lints"
pass "chart lints"

# The one intended difference: Kubernetes mounts the token as a file.
want=$(sed -e 's|^auth.token = .*|auth.tokenSource.type = "file"\nauth.tokenSource.file.path = "/var/run/prime-broker/token"|' -e 's/{{ .Envs.BROKER_HOST }}/broker-acme.example.com/' -e 's/{{ .Envs.JIRA_HOST }}/jira.example.com/' -e 's/{{ .Envs.CONFLUENCE_HOST }}/wiki.example.com/' \
  -e 's/{{ .Envs.GITHUB_API_HOST }}/api.github.com/' -e 's/{{ .Envs.GITHUB_CLONE_HOST }}/github.com/' "$ROOT/customer/frpc.toml" | norm)
got=$(render "${ALL[@]}" | config | norm)
[ -n "$got" ] && [ "$want" = "$got" ] || fail "chart and frpc.toml have the same settings" "$(diff <(echo "$want") <(echo "$got") || true)"
pass "chart and frpc.toml have the same settings"

image=$(awk '$1=="image:"{print $2}' "$ROOT/customer/docker-compose.yml")
render "${ALL[@]}" | grep -qF "image: \"$image\"" || fail "chart and docker-compose.yml use the same image" "$image"
pass "chart and docker-compose.yml use the same image"

one=$(render --set brokerHost=broker-acme.example.com --set systems.jira=jira.example.com | config | grep -E '^(name|localIP)')
[ "$one" = $'name = "jira"\nlocalIP = "jira.example.com"' ] || fail "only the systems you set are reachable" "$one"
pass "only the systems you set are reachable"

refused "broker address is required" "brokerHost is required" --set systems.jira=jira.example.com
refused "at least one system is required" "at least one hostname" --set brokerHost=broker-acme.example.com
refused "https:// in a hostname refused" "systems/jira" "${ALL[@]}" --set systems.jira=https://jira.example.com
refused "misspelled setting refused" "jria" "${ALL[@]}" --set systems.jria=jira.example.com

refused "https:// in the broker address refused" "/brokerHost" "${ALL[@]}" --set brokerHost=https://broker-acme.example.com
refused "a port that isn't one refused" "egressPorts" "${ALL[@]}" --set 'networkPolicy.egressPorts={99999}'
refused "a cut-off image digest refused" "digest" "${ALL[@]}" --set image.digest=sha256:abc

# has <what> <text> [helm arguments], and lacks: the rendered chart contains the text, or doesn't
has() { local out; out=$(render "${ALL[@]}" "${@:3}") || fail "$1"; case "$out" in *"$2"*) pass "$1" ;; *) fail "$1" "$out" ;; esac; }
lacks() { local out; out=$(render "${ALL[@]}" "${@:3}") || fail "$1"; case "$out" in *"$2"*) fail "$1" "$out" ;; *) pass "$1" ;; esac; }
has "your own image, without a digest" 'image: "registry.example.com/frpc:dev"' --set image.repository=registry.example.com/frpc --set image.tag=dev --set image.digest=
has "registry login" $'imagePullSecrets:\n        - name: my-registry' --set 'imagePullSecrets[0].name=my-registry'
has "your own token Secret" $'secretName: my-secret\n            items:\n              - key: my-key\n                path: token' --set tokenSecret.name=my-secret --set tokenSecret.key=my-key
lacks "the chart never creates a Secret" 'kind: Secret'
has "your own health check" 'command: ["/usr/bin/check","connected"]' --set 'readinessCommand={/usr/bin/check,connected}'
has "another outbound port" '{ protocol: TCP, port: 8443 }' --set 'networkPolicy.egressPorts={443,8443}'
lacks "only port 443 by default" 'port: 8443'
lacks "OpenShift can assign the user" 'runAsUser' --set podSecurityContext.runAsUser=null --set podSecurityContext.runAsGroup=null
has "extra settings" $'env:\n            - name: TZ\n              value: UTC' --set 'extraEnv[0].name=TZ' --set 'extraEnv[0].value=UTC'
sum() { render "${ALL[@]}" "$@" | awk '/checksum\/config:/{print $2}'; }
[ -n "$(sum)" ] && [ "$(sum)" = "$(sum)" ] && [ "$(sum)" != "$(sum --set systems.jira=other.example.com)" ] || fail "a changed hostname restarts the broker"
pass "a changed hostname restarts the broker"

manifest() {
  cat <<'HEAD'
# Prime Broker for Kubernetes, without Helm. See docs/install-kubernetes.md.
# 1. Replace broker-acme.example.com (twice), jira.example.com and wiki.example.com with your own hostnames.
#    For GitHub Enterprise Server, replace api.github.com and github.com too.
# 2. Delete the [[proxies]] block of any system Prime shouldn't reach.
# Generated from the Helm chart by test/chart.sh.
HEAD
  render "${ALL[@]}" | sed -e '/^# Source:/d' -e '/checksum\/config:/d' -e '/^      annotations:$/d'
}
[ -z "${UPDATE:-}" ] || manifest > "$MANIFEST"
diff -B "$MANIFEST" <(manifest) >/dev/null || fail "broker.yaml matches the chart" "Run UPDATE=1 test/chart.sh"
pass "broker.yaml matches the chart"
echo "Chart checks passed"
