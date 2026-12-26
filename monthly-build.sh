#!/usr/bin/env bash
# Rebuild the TrainGuessr graph from today's OpenStreetMap data and put it in service.
# The running graph is replaced only by one that answers the same test routes; if the
# service does not come back with the new one, the old one returns.
# Usage: monthly-build.sh   (needs docker, osmium, curl; about 40 GB free for a while)
#   OSRM_OUTPUT   folder the service reads (default: ./output)
#   OSRM_STACK    folder of the compose.yaml with the service (empty: no restart)
#   OSRM_NOTIFIER program told about a failure (optional)
set -euo pipefail

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
output=$(cd -- "${OSRM_OUTPUT:-$repo/output}" && pwd -P)
stack=${OSRM_STACK:-}
service=${OSRM_SERVICE:-osrm-backend}
url=${OSRM_URL:-http://127.0.0.1:5000}
image=osrm/osrm-backend:v5.22.0  # the version that serves the graph
source=${OSRM_SOURCE:-https://download.geofabrik.de}
need_gb=${OSRM_NEED_GB:-60}
memory=${OSRM_MEMORY:-7g}      # over it only this build is stopped, never the host's services
work="$output/.build"
probe=osrm-monthly-probe
# Longitude,latitude pairs: Milano-Bologna, Paris-Lyon, Wien-Salzburg, Madrid-Sevilla, Malmö-Stockholm
routes=${OSRM_ROUTES:-"9.2045,45.4865;11.3426,44.5058 2.3735,48.8443;4.8594,45.7605 16.3761,48.1851;13.0458,47.8130 -3.6892,40.4065;-5.9755,37.3921 13.0005,55.6095;18.0586,59.3300"}

fail() {
    echo "$1" >&2
    [[ -n ${OSRM_NOTIFIER:-} ]] && "$OSRM_NOTIFIER" --source osrm-train-profile --status failure \
        --action "Monthly OSRM build" "$1" || true
    exit 1
}
cleanup() {
    docker rm -f "$probe" >/dev/null 2>&1 || true
    rm -rf -- "$work"
}
metres() {  # server route -> whole metres, empty when there is no route
    curl -fsS -m 20 "$1/route/v1/train/$2?overview=false" 2>/dev/null \
        | sed -n 's/.*"code":"Ok".*/&/p' | grep -o '"distance":[0-9.]*' | tail -n 1 | sed 's/.*://; s/\..*//' || true
}
wait_for() {  # server
    for _ in $(seq "${OSRM_TRIES:-60}"); do
        [[ -n $(metres "$1" "${routes%% *}") ]] && return 0
        sleep 2
    done
    return 1
}
osrm() { docker run --rm --platform linux/amd64 -m "$memory" -v "$work:/build" -v "$repo:/opt/host:ro" "$image" "$@"; }

exec 9>"$output/.build.lock"
if command -v flock >/dev/null; then flock -n 9 || fail "Another build is running."; fi
trap cleanup EXIT
trap 'fail "The build stopped at line $LINENO; the graph in service was not touched."' ERR
cleanup
mkdir -p "$work/trainguessr"
free=$(df -Pk "$output" | awk 'NR==2 {print int($4 / 1048576)}')
[[ $free -ge $need_gb ]] || fail "Only $free GB free, $need_gb needed."

parts=()
while read -r country; do
    [[ -z $country || $country == \#* ]] && continue
    raw="$work/${country//\//-}.osm.pbf"
    curl -fsSL --retry 5 --retry-delay 60 -C - -o "$raw" "$source/$country-latest.osm.pbf"
    osmium tags-filter --no-progress --overwrite --expressions="$repo/filter.params" "$raw" -o "$raw.rail.osm.pbf"
    rm -f -- "$raw"
    parts+=("$raw.rail.osm.pbf")
done < "${OSRM_COUNTRIES:-$repo/countries.wanted}"
osmium merge --no-progress --overwrite "${parts[@]}" -o "$work/trainguessr/filtered.osm.pbf"
rm -f -- "${parts[@]}"

osrm osrm-extract -p /opt/host/trainguessr.lua /build/trainguessr/filtered.osm.pbf
osrm osrm-partition /build/trainguessr/filtered.osrm
osrm osrm-customize /build/trainguessr/filtered.osrm

# The new graph must give every test route, at most 15% away from the one in service.
docker run -d --name "$probe" --platform linux/amd64 -p 127.0.0.1::5000 -v "$work:/build:ro" \
    "$image" osrm-routed --algorithm mld /build/trainguessr/filtered.osrm >/dev/null
new_url="http://$(docker port "$probe" 5000/tcp | head -n 1)"     # docker picks a free port
wait_for "$new_url" || fail "The new graph does not answer; the old one stays."
for route in $routes; do
    new=$(metres "$new_url" "$route")
    old=$(metres "$url" "$route")
    [[ -n $new ]] || fail "The new graph has no route for $route; the old one stays."
    if [[ -n $old ]] && (( (new > old ? new - old : old - new) * 100 > old * 15 )); then
        fail "Route $route: $new m instead of $old m; the old graph stays."
    fi
done
docker rm -f "$probe" >/dev/null

restart() { [[ -z $stack ]] || (cd "$stack" && docker compose restart "$service"); }
rm -rf -- "$output/trainguessr.previous"
[[ ! -e $output/trainguessr ]] || mv -- "$output/trainguessr" "$output/trainguessr.previous"
mv -- "$work/trainguessr" "$output/trainguessr"
if [[ -n $stack ]] && { ! restart || ! wait_for "$url"; }; then
    mv -- "$output/trainguessr" "$work/failed"
    [[ ! -e $output/trainguessr.previous ]] || mv -- "$output/trainguessr.previous" "$output/trainguessr"
    restart || true
    fail "The service did not come back with the new graph; the old one was put back."
fi
echo "New graph in service: $(du -sh "$output/trainguessr" | cut -f1), $(date -u +%F)."
