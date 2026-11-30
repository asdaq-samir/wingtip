#!/usr/bin/env bash
# The browser suite's stack with no way out (docs/CI.md, "No live internet"):
#
#   e2e_closed.sh on       once the planner is warm, a firewall rule on the runner
#                          refuses every connection from the compose network to
#                          anything outside it, and logs each (DNS still answers,
#                          so the refused address has a name to be found by)
#   e2e_closed.sh report   what was refused, by host, and exit 1 if anything was;
#                          e2e.sh runs it when the suite ends, so a service that
#                          fetched live data during the run fails the shard and
#                          names the host (ci.yml's e2e)
#
# Only on a GitHub runner (it needs iptables and sudo); elsewhere both are
# no-ops. The warm-up before `on` may fetch (a cold cache's FAA files); the
# suite never. The host of a refused address is the one a service's own log
# names (its failing URL), else the known hosts' addresses (the names in the
# services' clients, resolved here), else the address itself.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
[ -n "${GITHUB_ACTIONS:-}" ] || exit 0
tag=WINGTIP-OUTSIDE
compose() { docker compose -f docker-compose.yml -f infra/docker-compose.ci.yml "$@"; }
subnet() { # the first network the planner is on, as its gateway's address and prefix, made a network address
  docker inspect -f '{{range .NetworkSettings.Networks}}{{.Gateway}}/{{.IPPrefixLen}}{{"\n"}}{{end}}' "$(compose ps -q planner | head -1)" |
    grep -m1 '/' | python3 -c 'import ipaddress, sys; print(ipaddress.ip_network(sys.stdin.read().strip(), strict=False))'
}

case "${1:-}" in
  on)
    net=$(subnet)
    echo "e2e: the stack closed to the outside (from $net)"
    sudo iptables -I DOCKER-USER -s "$net" ! -d "$net" -j REJECT
    sudo iptables -I DOCKER-USER -s "$net" ! -d "$net" -m limit --limit 20/second --limit-burst 200 -j LOG --log-prefix "$tag "
    # DNS answers, so the connection that follows is to a named host's address.
    sudo iptables -I DOCKER-USER -s "$net" -p udp --dport 53 -j RETURN
    sudo iptables -I DOCKER-USER -s "$net" -p tcp --dport 53 -j RETURN
    ;;
  report)
    refused=$(sudo dmesg 2> /dev/null | grep "$tag " | sed -nE 's/.* SRC=([0-9.]+) DST=([0-9.]+) .* PROTO=([A-Z]+).* DPT=([0-9]+).*/\2 \3 \4 \1/p' || true)
    [ -n "$refused" ] || { echo "e2e: the stack reached no outside host"; exit 0; }
    # Names: the services' own logs' outside URLs, and the known hosts' addresses.
    known=$(mktemp)
    trap 'rm -f "$known"' EXIT
    # The hosts the services' clients name (a new one is found by its address and the logs below).
    grep -rhoE "https?://[A-Za-z0-9.-]+\.(gov|com|org|net)" services/planner/app services/planner/wingtip services/weather/app services/gateway/src/main --include='*.py' --include='*.java' --include='*.yml' 2> /dev/null |
      sed -E 's#https?://##' | sort -u | grep -vE '(example|test|localhost|w3|opengis)' | while read -r h; do
      for ip in $(getent ahostsv4 "$h" 2> /dev/null | awk '{ print $1 }' | sort -u); do echo "$ip $h"; done
    done > "$known" || true
    echo "::error title=No live internet::the stack reached outside hosts during the suite (docs/CI.md, \"No live internet\"):"
    awk '{ print $1, $2, $3 }' <<< "$refused" | sort | uniq -c | sort -rn | while read -r n ip proto port; do
      names=$(awk -v ip="$ip" '$1 == ip { print $2 }' "$known" | paste -sd, -)
      echo "::error::$n refused: ${names:-unknown host} ($ip, $proto $port)"
    done
    for service in $(compose ps -a --services 2> /dev/null); do
      urls=$(compose logs --no-color "$service" 2> /dev/null | grep -oE "https?://[A-Za-z0-9.-]+" | grep -vE "localhost|127\.0\.0\.1|://(db|planner|gateway|weather|mailpit|ingest|jobs)\b" | sort | uniq -c | sort -rn | head -8 || true)
      [ -z "$urls" ] || { echo "::error::$service's log (the warm-up's too) names: $(tr -s ' \n' ' ' <<< "$urls")"; }
    done
    exit 1
    ;;
  *) echo "usage: e2e_closed.sh on|report" >&2 && exit 2 ;;
esac
