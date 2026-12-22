#!/usr/bin/env bash
# End-to-end test: the real deployment files, with mock Jira, Confluence and GitHub behind the broker.
#   test/e2e.sh        broker on Docker Compose. Needs Docker with Compose, and openssl.
#   test/e2e.sh helm   broker on Kubernetes, from the Helm chart. Also needs helm, kind and kubectl.
# The two can run at the same time. Set KEEP=1 to leave everything running afterwards.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE="${1:-compose}"
case "$MODE" in
  compose) NET=10.231.77 ;;
  helm) NET=10.231.79 ;;
  *) echo "usage: test/e2e.sh [compose|helm]"; exit 2 ;;
esac
P="pbtest-$MODE"
export TMP_DIR="$ROOT/test/.tmp/$MODE" WAN="$P-wan"
export ENV_FILE="$TMP_DIR/env" CADDYFILE="$TMP_DIR/Caddyfile" KUBECONFIG="$TMP_DIR/kubeconfig"
CURL_IMAGE="${CADDY_IMAGE:-caddy:2}"   # Alpine image that has wget

prime()    { docker compose -p "$P-prime"    -f "$ROOT/prime/docker-compose.yml"    -f "$ROOT/test/prime.override.yml"    "$@"; }
customer() { docker compose -p "$P-customer" -f "$ROOT/customer/docker-compose.yml" -f "$ROOT/test/customer.override.yml" "$@"; }

broker_logs() { if [ "$MODE" = helm ]; then kubectl logs deployment/prime-broker "$@"; else customer logs "$@"; fi; }

cleanup() {
  if [ "$MODE" = helm ]; then kind delete cluster --name "$P" >/dev/null 2>&1 || true; fi
  prime down -v --remove-orphans >/dev/null 2>&1 || true
  customer down -v --remove-orphans >/dev/null 2>&1 || true
  docker network rm "$WAN" >/dev/null 2>&1 || true
}
finish() {
  code=$?
  if [ "$code" -ne 0 ]; then prime logs --tail 20 || true; broker_logs --tail 20 || true; fi
  [ -n "${KEEP:-}" ] || cleanup
  exit "$code"
}

# get <source ip> <url> [wget args]: request from a throwaway container at that address
get() {
  local ip=$1 url=$2; shift 2
  docker run --rm --network "$WAN" --ip "$ip" -v "$TMP_DIR:/test:ro" -e SSL_CERT_FILE=/test/hub-ca.crt \
    -e no_proxy='*' --entrypoint wget "$CURL_IMAGE" -T 20 -qO- "$@" "$url" 2>&1
}
from_prime()   { get "$NET.200" "$@"; }
from_outside() { get "$NET.201" "$@"; }
pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; echo "${2:-}"; exit 1; }
expect() { case "$3" in *"$2"*) pass "$1" ;; *) fail "$1" "$3" ;; esac; }
wait_up() { for _ in $(seq 1 45); do from_prime https://jira-acme.hub.test/ >/dev/null && return 0; sleep 1; done; return 1; }

cleanup; trap finish EXIT
rm -rf "$TMP_DIR"; mkdir -p "$TMP_DIR"; cd "$TMP_DIR"

# start_broker, broker_exec, stop_broker, and try_broker <VAR=value>, which prints the log of a second broker with that setting
if [ "$MODE" = helm ]; then
  CHART="$ROOT/customer/helm"
  chart() {   # chart <release> <token secret> <CA file>
    helm upgrade --install "$1" "$CHART" --set brokerHost=broker-acme.hub.test --set tokenSecret.name="$2" \
      --set systems.jira=jira.corp.test --set systems.confluence=wiki.corp.test --set systems.githubApi=ghe.corp.test --set systems.githubClone=ghe.corp.test \
      --set 'extraEnv[0].name=SSL_CERT_FILE' --set "extraEnv[0].value=/test/$3" \
      --set 'extraVolumes[0].name=ca' --set 'extraVolumes[0].configMap.name=test-ca' \
      --set 'extraVolumeMounts[0].name=ca' --set 'extraVolumeMounts[0].mountPath=/test' >/dev/null
  }
  start_broker() {
    customer up -d --quiet-pull mock
    docker network connect "$WAN" "$P-control-plane"
    docker network connect "$P-customer_corp" "$P-control-plane"
    kubectl create configmap test-ca --from-file=hub-ca.crt --from-file=corp-ca.crt >/dev/null
    grep '^BROKER_TOKEN=' env > token.env
    kubectl create secret generic prime-broker-token --from-env-file=token.env >/dev/null
    kubectl create secret generic wrong-token --from-literal=BROKER_TOKEN=wrong >/dev/null
    chart prime-broker prime-broker-token hub-ca.crt
    kubectl rollout status deployment/prime-broker --timeout=120s
  }
  broker_exec() { kubectl exec deployment/prime-broker -- "$@"; }
  stop_broker() { kubectl scale deployment/prime-broker --replicas=0 >/dev/null; kubectl wait --for=delete pod -l app.kubernetes.io/instance=prime-broker --timeout=60s >/dev/null; }
  try_broker() {
    case "$1" in
      BROKER_TOKEN=*) chart try-token wrong-token hub-ca.crt; set -- try-token-prime-broker ;;
      SSL_CERT_FILE=*) chart try-ca prime-broker-token corp-ca.crt; set -- try-ca-prime-broker ;;
    esac
    kubectl rollout status "deployment/$1" --timeout=60s >/dev/null; sleep 4; kubectl logs "deployment/$1"
    kubectl scale "deployment/$1" --replicas=0 >/dev/null
  }
else
  start_broker() { customer up -d --quiet-pull; }
  broker_exec() { customer exec -T broker "$@"; }
  stop_broker() { customer stop broker >/dev/null 2>&1; }
  try_broker() { customer run --rm -T -e "$1" broker -c /etc/frp/frpc.toml 2>&1 & local pid=$!; sleep 6; docker ps -q --filter "name=$P-customer-broker-run" | xargs -r docker kill >/dev/null; wait "$pid" || true; }
fi

# A private CA for the mock corporate systems
openssl req -x509 -newkey rsa:2048 -nodes -keyout corp-ca.key -out corp-ca.crt -days 2 -subj /CN=CorpCA 2>/dev/null
openssl req -newkey rsa:2048 -nodes -keyout corp.key -out corp.csr -subj /CN=corp 2>/dev/null
printf 'subjectAltName=DNS:jira.corp.test,DNS:wiki.corp.test,DNS:ghe.corp.test' > ext
openssl x509 -req -in corp.csr -CA corp-ca.crt -CAkey corp-ca.key -CAcreateserial -days 2 -extfile ext -out corp.crt 2>/dev/null

cat > env <<EOF
BROKER_TOKEN=$(openssl rand -hex 32)
BROKER_HOST=broker-acme.hub.test
CUSTOMER=acme
DOMAIN=hub.test
PRIME_SOURCE_CIDR=$NET.200/32
JIRA_HOST=jira.corp.test
CONFLUENCE_HOST=wiki.corp.test
GITHUB_API_HOST=ghe.corp.test
GITHUB_CLONE_HOST=ghe.corp.test
EOF
# Same Caddyfile, but with a local CA instead of public certificates
{ printf '{\n\tlocal_certs\n\tskip_install_trust\n}\n'; cat "$ROOT/prime/Caddyfile"; } > Caddyfile

docker network create --subnet "$NET.0/24" "$WAN" >/dev/null
if [ "$MODE" = helm ]; then kind create cluster --name "$P" --wait 120s >kind.log 2>&1 & KIND=$!; fi
prime up -d --quiet-pull
for _ in $(seq 1 30); do
  prime exec -T caddy cat /data/caddy/pki/authorities/local/root.crt > hub-ca.crt 2>/dev/null && break; sleep 1
done
[ -s hub-ca.crt ] || fail "hub certificate"
chmod -R a+rX "$TMP_DIR"
if [ "$MODE" = helm ]; then wait "$KIND" || fail "cluster starts" "$(cat kind.log)"; fi
start_broker
wait_up || fail "broker connects" "$(from_prime https://jira-acme.hub.test/)"
pass "broker connects"

for pair in jira:jira wiki:wiki git:ghe git-clone:ghe; do
  out=$(from_prime "https://${pair%%:*}-acme.hub.test/" --header 'Authorization: Bearer x')
  expect "${pair%%:*} route, real hostname and token passed on" "{\"host\": \"${pair##*:}.corp.test\", \"auth\": \"Bearer x\"}" "$out"
done

bytes=$(from_prime https://git-clone-acme.hub.test/big | wc -c | tr -d ' ')
expect "200 MB download" 209715200 "$bytes"
expect "request from outside Prime refused" 403 "$(from_outside https://jira-acme.hub.test/ || true)"
expect "nothing else served on the broker hostname" 404 "$(from_outside https://broker-acme.hub.test/ || true)"

listening=$(broker_exec sh -c 'cat /proc/net/tcp; cat /proc/net/tcp6 2>/dev/null || true' | awk '$4=="0A" && $2 !~ /^0B00007F/' | wc -l | tr -d ' ')
expect "broker has no listening ports" 0 "$listening"

prime restart hub >/dev/null 2>&1
wait_up || fail "reconnects after hub restart"
pass "reconnects after hub restart"

stop_broker
expect "route closes when the broker stops" 502 "$(from_prime https://jira-acme.hub.test/ || true)"
expect "wrong token refused" "register control error" "$(try_broker BROKER_TOKEN=wrong)"
expect "untrusted hub certificate refused" "failed to verify certificate" "$(try_broker SSL_CERT_FILE=/test/corp-ca.crt)"
if [ "$MODE" = helm ]; then
  kubectl apply --dry-run=server -f "$ROOT/customer/kubernetes/broker.yaml" -n kube-public >/dev/null || fail "Kubernetes accepts broker.yaml"
  pass "Kubernetes accepts broker.yaml"
fi
echo "All checks passed ($MODE)"
