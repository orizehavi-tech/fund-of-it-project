# Northern Lights: Kp Forecast Accuracy

Ori Zehavi and Tal Roup

Repository: https://github.com/orizehavi-tech/fund-of-it-project

## 1. What We Collect and Why

We collect Kp forecasts from NOAA and GFZ, together with reported Kp values from GFZ. We want to find out how accurate each forecast is and how accuracy changes with the time remaining until the predicted interval.

The Kp index measures geomagnetic activity on a scale of 0 to 9. It does not directly measure Northern Lights visibility at a specific location.

We collected four initial samples and then created `bin/collect.sh` to automate the process. Data collection is now scheduled every three hours on the course server using cron.

## 2. Data Schema

Each collection saves the three source responses, their URLs and retrieval times in one JSON file under `raw/YYYY-MM-DD/HHMM.json`, using UTC.

The planned `data/dataset.csv` will contain the following columns:

- `collected_at_utc`: collection time.
- `source`: data provider and product.
- `record_type`: forecast or observation.
- `interval_start_utc`: start of the three-hour interval.
- `kp_value`: forecast or reported Kp value.
- `hours_ahead_at_collection`: time until the forecast interval, in hours.
- `value_status`: predicted or the reported GFZ status.

Forecasts and observations will be matched by interval start time. More details are available in [SOURCE.md](SOURCE.md).

## 3. How to Run the Project

The collection script requires Bash, curl and jq. From the project root, run:

```bash
bash bin/collect.sh
```

The script downloads and validates the JSON responses before saving a new snapshot. It does not overwrite existing samples.

We configured cron on the course server to collect data every three hours and verified that new JSON files were created automatically on December 4, 2026. The remaining project scripts have not been added to the repository yet.

## 4. Findings

We are still collecting data. We have not analysed forecast accuracy yet.

## 5. What Broke and How We Fixed It

On December 3, 2026, our first attempt to copy the project to the course server using rsync failed because the SSH connection closed. We tested the SSH connection directly and then ran rsync again successfully. We could not confirm why the connection had closed. We also checked that the collection script ran on the server.

## 6. What We Would Do Differently

To be updated as we gain more experience with the project.
