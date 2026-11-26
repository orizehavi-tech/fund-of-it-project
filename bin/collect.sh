#!/usr/bin/env bash
# collect.sh - download one Kp snapshot (NOAA forecast, GFZ forecast, GFZ recorded Kp)
# and save it as raw/YYYY-mm-dd/HHMM.json (UTC).
# Run from the project root, no arguments. Exit 0 on success.
set -euo pipefail

NOAA_URL="https://services.swpc.noaa.gov/products/noaa-planetary-k-index-forecast.json"
GFZ_FC_URL="https://spaceweather.gfz.de/fileadmin/Kp-Forecast/CSV/kp_product_file_FORECAST_PAGER_SWIFT_LAST.json"

# One timestamp for the whole run, UTC only
now_epoch=$(date -u +%s)
day=$(date -u -d "@$now_epoch" +%Y-%m-%d)
hhmm=$(date -u -d "@$now_epoch" +%H%M)
collected_at=$(date -u -d "@$now_epoch" +%Y-%m-%dT%H:%M:%SZ)

# GFZ recorded Kp: from 00:00 UTC two days ago until now
kp_start=$(date -u -d "@$((now_epoch - 2*24*3600))" +%Y-%m-%dT00:00:00Z)
GFZ_KP_URL="https://kp.gfz.de/app/json/?start=${kp_start}&end=${collected_at}&index=Kp"

out_dir="raw/$day"
out_file="$out_dir/$hhmm.json"

# raw/ is append-only: never overwrite an existing sample
if [ -e "$out_file" ]; then
    echo "collect.sh: $out_file already exists, not overwriting" >&2
    exit 1
fi

# Work in a temp dir outside raw/ so a half-written file never lands in raw/
mkdir -p tmp
work=$(mktemp -d tmp/collect.XXXXXX)
trap 'rm -rf "$work"' EXIT

# Download each source; --fail = HTTP errors count as failure, timeouts so cron never hangs
fetch() {
    curl -sS --fail --location --connect-timeout 15 --max-time 60 \
         --retry 2 --retry-delay 5 "$1" > "$2"
    jq empty "$2"                      # must be valid JSON
    date -u +%Y-%m-%dT%H:%M:%SZ > "$2.time"
}

fetch "$NOAA_URL"   "$work/noaa.json"
fetch "$GFZ_FC_URL" "$work/gfz_fc.json"
fetch "$GFZ_KP_URL" "$work/gfz_kp.json"

# Build one snapshot in the same structure as the manual samples
jq -n \
  --arg collected "$collected_at" \
  --arg completed "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --arg noaa_url "$NOAA_URL"   --arg noaa_t "$(cat "$work/noaa.json.time")" \
  --arg fc_url   "$GFZ_FC_URL" --arg fc_t   "$(cat "$work/gfz_fc.json.time")" \
  --arg kp_url   "$GFZ_KP_URL" --arg kp_t   "$(cat "$work/gfz_kp.json.time")" \
  --slurpfile noaa "$work/noaa.json" \
  --slurpfile fc   "$work/gfz_fc.json" \
  --slurpfile kp   "$work/gfz_kp.json" \
  '{
     collected_at_utc: $collected,
     collection_completed_at_utc: $completed,
     sources: {
       NOAA_FORECAST: {url: $noaa_url, retrieved_at_utc: $noaa_t, data: $noaa[0]},
       GFZ_FORECAST:  {url: $fc_url,   retrieved_at_utc: $fc_t,   data: $fc[0]},
       GFZ_KP:        {url: $kp_url,   retrieved_at_utc: $kp_t,   data: $kp[0]}
     }
   }' > "$work/snapshot.json"

# Only now, when the file is complete, move it into raw/
mkdir -p "$out_dir"
mv -n "$work/snapshot.json" "$out_file"
echo "collect.sh: saved $out_file"
