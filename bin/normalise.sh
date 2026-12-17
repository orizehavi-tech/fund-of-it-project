#!/bin/bash
set -euo pipefail

rm -f data/dataset.csv
mkdir -p data

echo 'collected_at_utc,source,record_type,interval_start_utc,kp_value,hours_ahead_at_collection,value_status' > data/dataset.csv

jq -r '
    def forecast($collected; $source; $interval; $kp):
        ((($interval | fromdateiso8601) - ($collected | fromdateiso8601)) / 3600) as $hours
        | select($hours >= 0)
        | [$collected, $source, "forecast", $interval, $kp, $hours, "predicted"];

    .collected_at_utc as $collected
    | .sources as $sources
    | (
        ($sources.NOAA_FORECAST.data[]
         | select(.observed == "predicted")
         | forecast($collected; "NOAA_FORECAST"; (.time_tag + "Z"); .kp)),

        ($sources.GFZ_FORECAST.data
         | . as $gfz
         | .["Time (UTC)"] | to_entries[]
         | (.value | strptime("%d-%m-%Y %H:%M") | strftime("%Y-%m-%dT%H:%M:%SZ")) as $interval
         | forecast($collected; "GFZ_FORECAST"; $interval; $gfz.median[.key])),

        ($sources.GFZ_KP.data
         | . as $gfz
         | .datetime | to_entries[]
         | [$collected, "GFZ_KP", "observation", .value, $gfz.Kp[.key], null, $gfz.status[.key]])
    )
    | @csv
' raw/*/*.json | LC_ALL=C sort >> data/dataset.csv
