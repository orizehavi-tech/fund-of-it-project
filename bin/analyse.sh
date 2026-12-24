#!/bin/bash
set -euo pipefail

if [ ! -s data/dataset.csv ]; then
    echo "Missing data/dataset.csv. Run bin/normalise.sh first." >&2
    exit 1
fi

TZ=UTC LC_ALL=C awk -F, '
function epoch(t) {
    gsub(/[-T:Z]/, " ", t)
    return mktime(t)
}
function absolute(x) {
    if (x < 0) return -x
    return x
}
function add_result(group) {
    count[group]++
    noaa_error[group] += absolute(noaa[key] - actual[interval])
    gfz_error[group] += absolute(gfz[key] - actual[interval])
    if (status[interval] == "pre") preliminary[group]++
}
BEGIN {
    OFS=","
    label[0]="all"
    label[1]="0-6"
    label[2]="6-12"
    label[3]="12-24"
    label[4]="24-48"
    label[5]="48+"
}
NR > 1 {
    gsub(/"/, "")
    if ($5 !~ /^[0-9]+([.][0-9]+)?$/ || $5 > 9) next
    interval=$4

    if ($3 == "observation" && $2 == "GFZ_KP") {
        if ($7 != "pre" && $7 != "def") next
        if (epoch($1) < epoch(interval) + 10800) next
        if (!(interval in actual) ||
            ($7 == "def" && status[interval] == "pre") ||
            ($7 == status[interval] && $1 > latest[interval])) {
            actual[interval]=$5
            status[interval]=$7
            latest[interval]=$1
        }
    }

    if ($3 == "forecast" && $6 ~ /^[0-9]+([.][0-9]+)?$/) {
        key=$1 SUBSEP interval
        target[key]=interval
        hours[key]=$6
        if ($2 == "NOAA_FORECAST") noaa[key]=$5
        if ($2 == "GFZ_FORECAST") gfz[key]=$5
    }
}
END {
    for (key in noaa) {
        interval=target[key]
        if (!(key in gfz) || !(interval in actual)) continue
        if (hours[key] < 6) group=1
        else if (hours[key] < 12) group=2
        else if (hours[key] < 24) group=3
        else if (hours[key] < 48) group=4
        else group=5
        add_result(0)
        add_result(group)
    }

    for (i=0; i<=5; i++) {
        if (count[i] > 0)
            print label[i], count[i], preliminary[i]+0, noaa_error[i]/count[i], gfz_error[i]/count[i]
        else
            print label[i], 0, 0, "null", "null"
    }
}
' data/dataset.csv | jq -Rn '
    [inputs | split(",") | {
        horizon_hours: .[0],
        matched_pairs: (.[1] | tonumber),
        preliminary_pairs: (.[2] | tonumber),
        noaa_mae_kp: (.[3] | fromjson),
        gfz_mae_kp: (.[4] | fromjson)
    }]
' > data/findings.json.tmp
mv data/findings.json.tmp data/findings.json
