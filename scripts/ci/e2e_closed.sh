#!/usr/bin/env bash
# The browser suite's stack watched for the outside (docs/CI.md, "No live
# internet"):
#
#   e2e_closed.sh on       once the planner is warm, the runner's firewall logs
#                          each new connection from the compose network to
#                          anything outside it, and the stack's DNS answers are
#                          written down, so an address has its host's name
#   e2e_closed.sh report   what was reached, by host; exit 1 if a host is not
#                          in e2e_outside_known.txt (a ratchet: that file only
#                          shrinks, as each host's answer comes from CI's own
#                          data). e2e.sh runs it when the suite ends, so a service
#                          that fetches live data fails the shard and names the host.
#
# Only on a GitHub runner (it needs iptables and sudo); elsewhere both are
# no-ops. The warm-up before `on` may fetch (a cold week's FAA files); the
# suite never should. A host is named by the stack's own DNS answers, else the
# clients' known hosts' addresses, else it is the address, which is unknown
# and fails.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
[ -n "${GITHUB_ACTIONS:-}" ] || exit 0
tag=WINGTIP-OUTSIDE
dns=${RUNNER_TEMP:-/tmp}/e2e-dns.txt
compose() { docker compose -f docker-compose.yml -f infra/docker-compose.ci.yml "$@"; }
subnet() { # the first network the planner is on, as its gateway's address and prefix, made a network address
  docker inspect -f '{{range .NetworkSettings.Networks}}{{.Gateway}}/{{.IPPrefixLen}}{{"\n"}}{{end}}' "$(compose ps -q planner | head -1)" |
    grep -m1 '/' | python3 -c 'import ipaddress, sys; print(ipaddress.ip_network(sys.stdin.read().strip(), strict=False))'
}

case "${1:-}" in
  on)
    net=$(subnet)
    echo "e2e: the stack's connections to the outside logged (from $net)"
    # The names its DNS answers give each address, to name a reached one by.
    command -v tcpdump > /dev/null || sudo apt-get install -y -qq tcpdump > /dev/null 2>&1 || true
    if command -v tcpdump > /dev/null; then
      sudo sh -c 'exec tcpdump -l -v -nn -i any -s 512 "udp src port 53" > "$1" 2> /dev/null' sh "$dns" &
    fi
    sudo iptables -I DOCKER-USER -s "$net" ! -d "$net" -p tcp -m conntrack --ctstate NEW -m limit --limit 50/second --limit-burst 500 -j LOG --log-prefix "$tag "
    ;;
  report)
    refused=$(sudo dmesg 2> /dev/null | grep "$tag " | sed -nE 's/.* SRC=([0-9.]+) DST=([0-9.]+) .* PROTO=([A-Z]+).* DPT=([0-9]+).*/\2 \3 \4 \1/p' || true)
    [ -n "$refused" ] || { echo "e2e: the stack reached no outside host"; exit 0; }
    # Names: the services' own logs' outside URLs, and the known hosts' addresses.
    known=$(mktemp)
    trap 'rm -f "$known"' EXIT
    # What the stack's DNS answered: "name address" for each A record.
    if [ -s "$dns" ]; then
      sudo pkill tcpdump 2> /dev/null || true
      sed -nE 's/.* q: A\? ([^ ]+)\. .*/\1 &/p' "$dns" | while read -r name line; do
        grep -oE ' A [0-9.]+' <<< "$line" | awk -v n="$name" '{ print $2, n }'
      done >> "$known"
    fi
    # An address no DNS answer named: Amazon's published ranges (S3's addresses
    # change by the minute), else its reverse name (the FAA's Akamai edge).
    ips=$(awk '{ print $1 }' <<< "$refused" | sort -u)
    aws=$(mktemp)
    curl -fsS --max-time 30 https://ip-ranges.amazonaws.com/ip-ranges.json -o "$aws" 2> /dev/null || echo '{"prefixes":[]}' > "$aws"
    for ip in $ips; do
      awk -v ip="$ip" '$1 == ip { found = 1 } END { exit !found }' "$known" && continue
      name=$(python3 -I - "$aws" "$ip" <<'PY'
import ipaddress, json, sys
ip = ipaddress.ip_address(sys.argv[2])
services = {p["service"] for p in json.load(open(sys.argv[1]))["prefixes"] if ip in ipaddress.ip_network(p["ip_prefix"])}
print("s3.amazonaws.com" if "S3" in services else "amazonaws.com" if services else "")
PY
) || name=""
      [ -n "$name" ] || name=$(getent hosts "$ip" 2> /dev/null | awk '{ print $2 }' | head -1 || true)
      [ -z "$name" ] || echo "$ip $name" >> "$known"
    done
    rm -f "$aws"
    # The hosts the services' clients name (a new one is found by its address and the logs below).
    grep -rhoE "https?://[A-Za-z0-9.-]+\.(gov|com|org|net|io|app)" services/planner/app services/planner/wingtip services/weather/app services/gateway/src/main --include='*.py' --include='*.java' --include='*.yml' 2> /dev/null |
      sed -E 's#https?://##' | sort -u | grep -vE '(example|test|localhost|w3|opengis)' | while read -r h; do
      for ip in $(getent ahostsv4 "$h" 2> /dev/null | awk '{ print $1 }' | sort -u); do echo "$ip $h"; done
    done >> "$known" || true
    # Each address by its names; a host is allowed when e2e_outside_known.txt lists it.
    list=$(grep -oE '^[A-Za-z0-9.-]+' "$(dirname "$0")/e2e_outside_known.txt" || true)
    bad=0
    # A name is listed when it is, or ends in a dot and, a listed host.
    listed() { local n h; for n in $(tr ',' ' ' <<< "$1"); do for h in $list; do [[ $n == "$h" || $n == *".$h" ]] && return 0; done; done; return 1; }
    while read -r n ip proto port; do
      names=$(awk -v ip="$ip" '$1 == ip { print $2 }' "$known" | sort -u | paste -sd, -)
      verdict=known
      if [ -z "$names" ] || ! listed "$names"; then verdict=NEW; bad=1; fi
      if [ "$verdict" = NEW ]; then
        echo "::error::$n new connections to ${names:-an unnamed host} ($ip, $proto $port): not in e2e_outside_known.txt"
      else
        echo "::warning::$n connections to ${names} (to be served from CI's data: e2e_outside_known.txt)"
      fi
    done < <(awk '{ print $1, $2, $3 }' <<< "$refused" | sort | uniq -c | sort -rn)
    [ "$bad" = 1 ] || exit 0
    echo "::error title=No live internet::the stack reached a host outside it during the suite (docs/CI.md, \"No live internet\")"
    for service in $(compose ps -a --services 2> /dev/null); do
      urls=$(compose logs --no-color "$service" 2> /dev/null | grep -oE "https?://[A-Za-z0-9.-]+" | grep -vE "localhost|127\.0\.0\.1|://(db|planner|gateway|weather|mailpit|ingest|jobs)\b" | sort | uniq -c | sort -rn | head -8 || true)
      [ -z "$urls" ] || { echo "::error::$service's log (the warm-up's too) names: $(tr -s ' \n' ' ' <<< "$urls")"; }
    done
    exit 1
    ;;
  *) echo "usage: e2e_closed.sh on|report" >&2 && exit 2 ;;
esac
