#!/usr/bin/env bash
# collect.sh - download one Kp snapshot (NOAA forecast, GFZ forecast, GFZ recorded Kp)
# and save it as raw/YYYY-mm-dd/HHMM.json (UTC).
# Run from the project root, no arguments. Exit 0 on success.
set -euo pipefail

NOAA_URL="https://services.swpc.noaa.gov/products/noaa-planetary-k-index-forecast.json"
GFZ_FC_URL="https://spaceweather.gfz.de/fileadmin/Kp-Forecast/CSV/kp_product_file_FORECAST_PAGER_SWIFT_LAST.json"

# Polite identification for the server admins
USER_AGENT="KpForecastAccuracy/1.0 (Ori Zehavi, Tal Roup; ori.zehavi@post.runi.ac.il; +https://github.com/orizehavi-tech/fund-of-it-project) curl"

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

# Work in a temp dir outside raw/ so a half-written or bad file never lands in raw/
mkdir -p tmp
work=$(mktemp -d tmp/collect.XXXXXX)
trap 'rm -rf "$work"' EXIT

fail() {
    echo "collect.sh: $*" >&2
    exit 1
}

# fetch NAME URL OUTFILE
# (a) --retry/--retry-delay: retry when no answer arrives (timeouts, refused connection, 5xx/429)
# (b) --max-time: give up on an attempt that hangs or downloads far more than expected
# (c) --user-agent: tell the server who we are
# (d) keep the file only if the HTTP response code is 200
fetch() {
    local name=$1 url=$2 out=$3 code
    code=$(curl -sS --location \
                --connect-timeout 15 --max-time 60 \
                --retry 5 --retry-delay 10 --retry-connrefused \
                --user-agent "$USER_AGENT" \
                --output "$out" --write-out '%{http_code}' \
                "$url") || fail "$name: curl failed (exit $?)"
    [ "$code" = "200" ] || fail "$name: HTTP $code from $url"
    date -u +%Y-%m-%dT%H:%M:%SZ > "$out.time"
}

# check NAME FILE JQ_FILTER - file must be non-empty, valid JSON and match the expected shape
check() {
    local name=$1 file=$2 filter=$3
    [ -s "$file" ] || fail "$name: empty response"
    jq -e "$filter" "$file" > /dev/null 2>&1 || fail "$name: not valid JSON or unexpected format"
}

fetch NOAA_FORECAST "$NOAA_URL"   "$work/noaa.json"
fetch GFZ_FORECAST  "$GFZ_FC_URL" "$work/gfz_fc.json"
fetch GFZ_KP        "$GFZ_KP_URL" "$work/gfz_kp.json"

# Checks follow the fields we committed to in SOURCE.md
# NOAA: every row has time_tag, kp and observed, and at least one row is a forecast
check NOAA_FORECAST "$work/noaa.json" \
  'type == "array" and length > 0
   and all(.[]; type == "object" and has("time_tag") and has("kp") and has("observed"))
   and any(.[]; .observed == "predicted")'
# GFZ forecast: non-empty Time (UTC) column, a numeric median for every time row
check GFZ_FORECAST "$work/gfz_fc.json" \
  'type == "object"
   and (.["Time (UTC)"] | type == "object" and length > 0)
   and (.median | type == "object")
   and (.median | keys) == (.["Time (UTC)"] | keys)
   and all(.median[]; type == "number")'
# GFZ recorded Kp: non-empty datetime list, with Kp and status lists of the same length
check GFZ_KP "$work/gfz_kp.json" \
  'type == "object"
   and (.datetime | type == "array" and length > 0)
   and (.Kp | length) == (.datetime | length)
   and (.status | length) == (.datetime | length)'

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

# Final check on the whole snapshot before it may enter raw/
check SNAPSHOT "$work/snapshot.json" \
  '(.sources | keys) == ["GFZ_FORECAST", "GFZ_KP", "NOAA_FORECAST"]'

# Only now, when the file is complete and checked, move it into raw/
mkdir -p "$out_dir"
mv -n "$work/snapshot.json" "$out_file"
[ -e "$out_file" ] || fail "could not move snapshot to $out_file"
echo "collect.sh: saved $out_file"
