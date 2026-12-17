#!/bin/bash
# gaps.sh - prints the date and time of raw/ files that cron should have created but are missing.
# cron on the server: 0 */3 * * *  (server time is Israel time, IST +0200)
# so collect.sh runs at 01,04,07,10,13,16,19,22 UTC and saves raw/YYYY-mm-dd/HHMM.json (UTC).
# Run from the project folder: bash bin/gaps.sh

# First cron run on the server: 2026-12-03 10:00 UTC (12:00 Israel time)
start=$(date -u -d "2026-12-03 10:00" +%s)
# Stop 10 minutes before now, so a run that is still in progress is not reported
now=$(( $(date -u +%s) - 600 ))

t=$start
while [ $t -le $now ]; do
    day=$(date -u -d "@$t" +%Y-%m-%d)
    hour=$(date -u -d "@$t" +%H)

    # A file may be a few minutes late (retries), so accept HH00 to HH09
    ls raw/$day/${hour}0?.json > /dev/null 2>&1
    if [ $? -ne 0 ]; then
        echo "Missing: $day $hour:00 UTC"
    fi

    # Next run is 3 hours later
    t=$(( t + 3*60*60 ))
done
