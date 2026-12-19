# Montgomery County Crime and Poverty SQL Analysis

This project uses MySQL to examine associations between reported crime and poverty across 15 selected ZIP-code areas in Montgomery County, Maryland. It combines 2022 reported-crime information with 2024 American Community Survey five-year poverty estimates.

The analysis is intended to identify patterns and associations—not to claim that poverty causes crime or that residents of particular ZIP codes are inherently more likely to commit crime.

## Project highlights

- Designed an eight-table normalized relational database in MySQL.
- Created a junction table to model the many-to-many relationship between incidents and offense classifications.
- Loaded and cleaned a 100-incident stratified sample covering 15 ZIP-code areas.
- Developed eight analytical SQL views using joins, filtering, aggregation, subqueries, `CASE` expressions, and data-quality checks.
- Compared ZIP-level poverty estimates with annual reported-offense measures while keeping aggregate statistics separate from incident-level records.
- Evaluated offense frequency, place patterns, police districts, geographic diversity, monthly coverage, and timestamp completeness.

## Key findings

- The five highest-poverty ZIP areas had 12,636 reported offenses, compared with 8,020 across the five lowest-poverty ZIP areas.
- Theft from motor vehicles was the most frequent offense classification in the selected incident sample.
- ZIP code 20903 had the highest poverty percentage among the selected areas, while ZIP code 20854 had the lowest.
- ZIP code 20910 had the highest reported-offense measure per 1,000 members of the ACS poverty-universe population, showing that poverty alone did not explain differences in reported crime.
- Results are associations based on a limited, nonrandom incident sample and crime and poverty data from different years.

## Repository contents

- `analysis_views.sql` — eight analytical MySQL views.
- `project_report.pdf` — project design, methods, findings, ethics considerations, limitations, and lessons learned.
- `erd.png` — entity-relationship diagram for the eight-table database.

## Database design

The database contains the following tables:

- `zip_codes`
- `poverty_statistics`
- `annual_offense_statistics`
- `place_types`
- `locations`
- `incident`
- `incident_offenses`
- `crime_types`

The `incident_offenses` table connects incidents with crime classifications through a composite primary key consisting of `incident_id` and `offense_code`.

## SQL techniques demonstrated

- Multi-table `INNER JOIN` and `LEFT JOIN`
- `WHERE` and `HAVING` filters
- `COUNT`, `SUM`, `AVG`, and `GROUP BY`
- Correlated and scalar subqueries
- Conditional calculations with `CASE`
- Division-by-zero protection with `NULLIF`
- Date filtering and formatting
- Data-quality and missing-value analysis
- Reusable analytical views

## Data sources

- [Montgomery County Crime Dataset](https://data.montgomerycountymd.gov/d/icn6-v9z3)
- [U.S. Census Bureau ACS 2024 Five-Year Table S1701](https://data.census.gov/table/ACSST5Y2024.S1701)

## Important limitations

- The incident analysis uses a 100-record stratified sample rather than the complete county dataset.
- The crime information is from 2022, while the poverty estimates are from the 2024 ACS five-year release.
- Police records represent reported and recorded incidents and may be influenced by reporting behavior, enforcement practices, and police presence.
- ZIP codes and Census ZIP Code Tabulation Areas are related but not perfectly equivalent geographic units.
- Findings should not be interpreted as evidence that poverty causes crime.

## Tools

MySQL, MySQL Workbench, SQL, Microsoft Excel

## Author

Favour Ogungbe — Information Science student at the University of Maryland, College Park
