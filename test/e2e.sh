#!/usr/bin/env bash
# End-to-end test: the real deployment files, with mock Jira, Confluence and GitHub behind the broker.
#   test/e2e.sh        broker on Docker Compose. Needs Docker with Compose, and openssl.
#   test/e2e.sh helm   broker on Kubernetes, from the Helm chart. Also needs helm, kind and kubectl.
#   IMAGES=minimal     either one, with the images built from images/ instead of the official frp ones
# They can all run at the same time. Set KEEP=1 to leave everything running afterwards.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE="${1:-compose}"
IMAGES="${IMAGES:-official}"
case "$MODE-$IMAGES" in
  compose-official) NET=10.231.77 ;;
  helm-official) NET=10.231.79 ;;
  compose-minimal) NET=10.231.81 ;;
  helm-minimal) NET=10.231.83 ;;
  *) echo "usage: [IMAGES=minimal] test/e2e.sh [compose|helm]"; exit 2 ;;
esac
P="pbtest-$MODE"; [ "$IMAGES" = official ] || P="$P-$IMAGES"
export TMP_DIR="$ROOT/test/.tmp/$P" WAN="$P-wan" MOCK_IMAGE="prime-broker/mock:$P"
export ENV_FILE="$TMP_DIR/env" CADDYFILE="$TMP_DIR/Caddyfile" KUBECONFIG="$TMP_DIR/kubeconfig"
CURL_IMAGE="${CADDY_IMAGE:-caddy:2}"   # Alpine image that has wget

PRIME=(-f "$ROOT/prime/docker-compose.yml" -f "$ROOT/test/prime.override.yml")
CUSTOMER=(-f "$ROOT/customer/docker-compose.yml" -f "$ROOT/test/customer.override.yml")
if [ "$IMAGES" = minimal ]; then PRIME+=(-f "$ROOT/test/minimal.prime.yml"); CUSTOMER+=(-f "$ROOT/test/minimal.customer.yml"); fi
prime()    { docker compose -p "$P-prime"    "${PRIME[@]}"    "$@"; }
customer() { docker compose -p "$P-customer" "${CUSTOMER[@]}" "$@"; }

broker_logs() { if [ "$MODE" = helm ]; then kubectl logs deployment/prime-broker "$@"; else customer logs "$@"; fi; }

cleanup() {
  if [ "$MODE" = helm ]; then kind delete cluster --name "$P" >/dev/null 2>&1 || true; fi
  prime down -v --remove-orphans >/dev/null 2>&1 || true
  customer down -v --remove-orphans >/dev/null 2>&1 || true
  docker network rm "$WAN" >/dev/null 2>&1 || true
  docker rmi "$MOCK_IMAGE" >/dev/null 2>&1 || true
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
# clone <token>: a real git clone of the mock's private repository from Prime's address, compared with the original
clone() {
  docker run --rm --network "$WAN" --ip "$NET.200" -v "$TMP_DIR:/test:ro" -e GIT_SSL_CAINFO=/test/hub-ca.crt -e GIT_TERMINAL_PROMPT=0 \
    -e no_proxy='*' "$MOCK_IMAGE" sh -c 'git clone -q "https://x-access-token:$1@$2/acme/app.git" /tmp/app &&
      git -C /tmp/app fsck --full 2>&1 && [ "$(git -C /tmp/app rev-parse HEAD)" = "$(git -C /repos/acme/app.git rev-parse HEAD)" ] &&
      echo "$(git -C /tmp/app rev-list --count HEAD) commits"' sh "$1" git-clone-acme.hub.test 2>&1
}
# retry <command>: for steps that download images, which can fail for a moment
retry() { for _ in 1 2 3; do "$@" && return 0; sleep 5; done; return 1; }
pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; echo "${2:-}"; exit 1; }
expect() { case "$3" in *"$2"*) pass "$1" ;; *) fail "$1" "$3" ;; esac; }
wait_up() { for _ in $(seq 1 45); do from_prime https://jira-acme.hub.test/ >/dev/null && return 0; sleep 1; done; return 1; }

# hardened <prime|customer> <service>: the running container meets these CIS Docker Benchmark controls
hardened() {
  local id report fails= control want got
  id=$("$1" ps -q "$2")
  report=$(docker inspect "$id" --format '4.1 non-root user|65534:65534|{{.Config.User}}
5.4 all capabilities dropped|[ALL]|{{.HostConfig.CapDrop}}
5.4 only the capability it needs|'"$([ "$2" = caddy ] && echo '[CAP_NET_BIND_SERVICE]' || echo none)"'|{{or .HostConfig.CapAdd "none"}}
5.5 not privileged|false|{{.HostConfig.Privileged}}
5.11 memory limit|true|{{ne (print .HostConfig.Memory) "0"}}
5.12 CPU priority|true|{{ne (print .HostConfig.CpuShares) "0"}}
5.13 read-only file system|true|{{.HostConfig.ReadonlyRootfs}}
5.16 own process namespace||{{.HostConfig.PidMode}}
5.17 own IPC namespace|private|{{.HostConfig.IpcMode}}
5.21 own UTS namespace||{{.HostConfig.UTSMode}}
5.22 and 5.26 default seccomp, no new privileges|[no-new-privileges:true]|{{.HostConfig.SecurityOpt}}
5.29 process limit|200|{{.HostConfig.PidsLimit}}
5.31 own user namespace||{{.HostConfig.UsernsMode}}
5.32 no Docker socket|false|{{range .Mounts}}{{if eq .Destination "/var/run/docker.sock"}}yes{{end}}{{end}}false') || fail "$2 can be inspected"
  while IFS='|' read -r control want got; do
    [ "$got" = "$want" ] || fails="$fails"$'\n'"$control: expected $want, got $got"
  done <<< "$report"
  [ -z "$fails" ] || fail "$2 meets the CIS container controls" "$fails"
  for _ in $(seq 1 45); do [ "$(docker inspect "$id" --format '{{.State.Health.Status}}')" = healthy ] && break; sleep 1; done
  expect "$2 meets the CIS container controls and is healthy" healthy "$(docker inspect "$id" --format '{{.State.Health.Status}}')"
}

cleanup; trap finish EXIT
rm -rf "$TMP_DIR"; mkdir -p "$TMP_DIR"; cd "$TMP_DIR"

# start_broker, broker_exec, stop_broker, and try_broker <VAR=value>, which prints the log of a second broker with that setting
if [ "$MODE" = helm ]; then
  CHART="$ROOT/customer/helm"
  IMAGE_VALUES=()
  [ "$IMAGES" = official ] || IMAGE_VALUES=(--set image.repository=prime-broker/frpc --set image.tag=dev --set image.digest= --set 'readinessCommand={/usr/bin/check,connected}')
  chart() {   # chart <release> <token secret> <CA file>
    helm upgrade --install "$1" "$CHART" --set brokerHost=broker-acme.hub.test --set tokenSecret.name="$2" \
      --set systems.jira=jira.corp.test --set systems.confluence=wiki.corp.test --set systems.githubApi=ghe.corp.test --set systems.githubClone=ghe.corp.test \
      --set 'extraEnv[0].name=SSL_CERT_FILE' --set "extraEnv[0].value=/test/$3" \
      --set 'extraVolumes[0].name=ca' --set 'extraVolumes[0].configMap.name=test-ca' \
      --set 'extraVolumeMounts[0].name=ca' --set 'extraVolumeMounts[0].mountPath=/test' ${IMAGE_VALUES[@]+"${IMAGE_VALUES[@]}"} >/dev/null
  }
  start_broker() {
    retry customer up -d --quiet-pull mock
    docker network connect "$WAN" "$P-control-plane"
    docker network connect "$P-customer_corp" "$P-control-plane"
    [ "$IMAGES" = official ] || kind load docker-image prime-broker/frpc:dev --name "$P" >/dev/null 2>&1
    # The cluster refuses any pod that doesn't meet the restricted Pod Security Standard.
    kubectl label namespace default pod-security.kubernetes.io/enforce=restricted >/dev/null
    kubectl create configmap test-ca --from-file=hub-ca.crt --from-file=corp-ca.crt >/dev/null
    grep '^BROKER_TOKEN=' env > token.env
    kubectl create secret generic prime-broker-token --from-env-file=token.env >/dev/null
    kubectl create secret generic wrong-token --from-literal=BROKER_TOKEN=wrong >/dev/null
    chart prime-broker prime-broker-token hub-ca.crt
    kubectl rollout status deployment/prime-broker --timeout=120s
  }
  broker_exec() { kubectl exec deployment/prime-broker -- "$@" 2>/dev/null; }
  health_command() { kubectl get deployment prime-broker -o jsonpath='{range .spec.template.spec.containers[0].readinessProbe.exec.command[*]}{@}{"\n"}{end}'; }
  # Run a program from the cluster node inside the broker's network
  broker_net() { docker exec "$P-control-plane" sh -c 'exec nsenter -t "$(pgrep -o -x frpc)" -n "$@"' sh "$@"; }
  stop_broker() { kubectl scale deployment/prime-broker --replicas=0 >/dev/null; kubectl wait --for=delete pod -l app.kubernetes.io/instance=prime-broker --timeout=60s >/dev/null; }
  try_broker() {
    case "$1" in
      BROKER_TOKEN=*) chart try-token wrong-token hub-ca.crt; set -- try-token-prime-broker ;;
      SSL_CERT_FILE=*) chart try-ca prime-broker-token corp-ca.crt; set -- try-ca-prime-broker ;;
    esac
    kubectl wait --for=jsonpath='{.status.phase}'=Running pod -l "app.kubernetes.io/instance=${1%-prime-broker}" --timeout=60s >/dev/null; sleep 4; kubectl logs "deployment/$1"
    kubectl scale "deployment/$1" --replicas=0 >/dev/null
  }
else
  start_broker() { retry customer up -d --quiet-pull; }
  broker_exec() { customer exec -T broker "$@"; }
  health_command() { docker inspect "$(customer ps -q broker)" --format '{{range .Config.Healthcheck.Test}}{{println .}}{{end}}' | sed -e 1d -e '/^$/d'; }
  # Run a program from another container inside the broker's network
  broker_net() { docker run --rm --network "container:$(customer ps -q broker)" --entrypoint "$1" "$CURL_IMAGE" "${@:2}"; }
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
[ "$(head -1 "$ROOT/prime/Caddyfile")" = "{" ] || fail "Caddyfile starts with its global options"
{ printf '{\n\tlocal_certs\n\tskip_install_trust\n'; tail -n +2 "$ROOT/prime/Caddyfile"; } > Caddyfile

if [ "$IMAGES" = minimal ]; then
  for t in frpc frps; do docker build -q --provenance=false --target "$t" -t "prime-broker/$t:dev" "$ROOT/images" >/dev/null || fail "image $t builds"; done
  if docker run --rm --entrypoint sh prime-broker/frpc:dev -c true >/dev/null 2>&1; then fail "the image has no shell"; fi
  pass "images build, without a shell"
fi

retry docker build -q --provenance=false ${PYTHON_IMAGE:+--build-arg "PYTHON_IMAGE=$PYTHON_IMAGE"} -f "$ROOT/test/mock.Dockerfile" -t "$MOCK_IMAGE" "$ROOT/test" >/dev/null || fail "mock image builds"
docker network create --subnet "$NET.0/24" "$WAN" >/dev/null
if [ "$MODE" = helm ]; then kind create cluster --name "$P" --wait 120s >kind.log 2>&1 & KIND=$!; fi
retry prime up -d --quiet-pull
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

expect "POST request, with its body" '{"host": "jira.corp.test", "body": "{\"jql\": \"project = A\"}"}' \
  "$(from_prime https://jira-acme.hub.test/rest/api/3/search --post-data '{"jql": "project = A"}')"
expect "git clone of a private repository" "3 commits" "$(clone test-git-token || true)"
expect "git clone with a wrong token refused" "Authentication failed" "$(clone wrong || true)"
bytes=$(from_prime https://git-clone-acme.hub.test/big | wc -c | tr -d ' ')
expect "200 MB download" 209715200 "$bytes"
expect "request from outside Prime refused" 403 "$(from_outside https://jira-acme.hub.test/ || true)"
expect "nothing else served on the broker hostname" 404 "$(from_outside https://broker-acme.hub.test/ || true)"

sockets=$(broker_net cat /proc/net/tcp /proc/net/tcp6)
case "$sockets" in *" 01 "*) ;; *) fail "the broker's own connections are listed" "$sockets" ;; esac
listening=$(echo "$sockets" | awk '$4=="0A" && $2 !~ /^0B00007F/' | wc -l | tr -d ' ')
expect "broker has no listening ports" 0 "$listening"

# The hub logs each request, allowed or refused, without tokens or anything after "?" in the address.
from_prime "https://jira-acme.hub.test/log-test?jql=secret-query" --header 'Authorization: Bearer secret-token' --header 'X-Api-Key: secret-key' >/dev/null
from_outside "https://jira-acme.hub.test/log-test?jql=secret-query" >/dev/null || true
requests() { prime logs --no-log-prefix caddy | grep -F '"uri":"/log-test"' | grep -F "\"remote_ip\":\"$1\"" | grep -F "\"status\":$2"; }
requests "$NET.200" 200 >/dev/null || fail "hub logs an allowed request" "$(prime logs --tail 5 caddy)"
requests "$NET.201" 403 >/dev/null || fail "hub logs a refused request" "$(prime logs --tail 5 caddy)"
pass "hub logs allowed and refused requests"

# The broker's own health check, run on demand
health=(); while IFS= read -r arg; do health+=("$arg"); done < <(health_command)
connected() { broker_exec "${health[@]}" >/dev/null 2>&1; }
connected || fail "health check passes while connected"
if [ "$MODE" = helm ]; then
  expect "ready while connected" True "$(kubectl get pod -l app.kubernetes.io/instance=prime-broker -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}')"
  hub_ip=$(docker inspect "$(prime ps -q caddy)" --format "{{(index .NetworkSettings.Networks \"$WAN\").IPAddress}}")
  dial() { broker_net timeout 5 bash -c "exec 3<>/dev/tcp/$hub_ip/$1" 2>&1 && echo open || echo blocked; }
  expect "outbound port 443 allowed" open "$(dial 443)"
  expect "other outbound ports blocked" blocked "$(dial 80)"
  expect "port 80 is open to others" open "$(docker exec "$P-control-plane" timeout 5 bash -c "exec 3<>/dev/tcp/$hub_ip/80" 2>&1 && echo open || echo blocked)"
else
  hardened prime hub; hardened prime caddy; hardened customer broker
fi

prime stop hub >/dev/null 2>&1
for _ in $(seq 1 15); do connected || break; sleep 1; done
if connected; then fail "health check fails while disconnected"; fi
pass "health check follows the connection"
prime start hub >/dev/null 2>&1
wait_up || fail "reconnects after hub restart"
pass "reconnects after hub restart"

stop_broker
expect "route closes when the broker stops" 502 "$(from_prime "https://jira-acme.hub.test/?jql=secret-query" --header 'X-Api-Key: secret-key' || true)"
case "$(prime logs)" in *secret-*) fail "no secrets in the hub's log" "$(prime logs | grep -F secret- | head -3)" ;; esac
pass "no secrets in the hub's log"
expect "wrong token refused" "register control error" "$(try_broker BROKER_TOKEN=wrong)"
expect "untrusted hub certificate refused" "failed to verify certificate" "$(try_broker SSL_CERT_FILE=/test/corp-ca.crt)"
if [ "$MODE" = helm ]; then
  kubectl apply --dry-run=server -f "$ROOT/customer/kubernetes/broker.yaml" -n kube-public >/dev/null || fail "Kubernetes accepts broker.yaml"
  pass "Kubernetes accepts broker.yaml"
fi
echo "All checks passed ($MODE, $IMAGES images)"
