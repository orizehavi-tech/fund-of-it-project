#!/bin/bash
# gaps.sh - prints the date and time of raw/ files that cron should have created but are missing.
# cron runs collect.sh every 3 hours:  0 */3 * * *
# collect.sh saves each file as raw/YYYY-mm-dd/HHMM.json (UTC time).

cd "$HOME/fund-of-it-project"

# The day cron started collecting on the course server
FIRST_DAY="2026-12-04"

# The first file of that day, e.g. raw/2026-12-04/0000.json
first_file=$(ls raw/$FIRST_DAY/*.json | head -1)

# Take the date and the hour out of the file path
day=$(echo $first_file | cut -d/ -f2)
hour=$(echo $first_file | cut -d/ -f3 | cut -c1-2)

# Convert the start time and the current time to seconds
start=$(date -u -d "$day $hour:00" +%s)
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
