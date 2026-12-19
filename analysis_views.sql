/*

SOURCE / INTERPRETATION NOTES
- Crime year: 2022. Source of poverty used by the amended report: 2024 ACS
  five-year Table S1701. Confirm the source prior to loading/relabeling any year.
- Because the uploaded loader sets @poverty_year = NULL, the statement will
  add ZERO poverty observations. Review the preflight outcome prior to proceeding.
- The poverty indicators are ZCTA-based. Postal ZIP codes and ZCTAs do not match.
- Annual crimes divided by the 2024 ACS poverty universe are cross-year comparison,
  NOT annual per-resident crime rate indicator.
- Incident-based analysis applies to the loaded nonrandom sample, not to annual counts.
  Selection of earliest records may greatly skew month/season trends.
- Victims represent incidents/offenses counts, NOT individuals. Same individual may
  appear in more than one offense/incident.
- There is no view that shows block addresses and coordinates.
- There is no view that uses redundant offense/victim fields from incident.

RUBRIC MATRIX (A JOIN; B filter; C meaningful aggregation;
               D link table + both source tables; E subquery)
Q1 vw_zip_poverty_offense_index     A B
Q2 vw_poverty_extremes_comparison   A B C     E
Q3 vw_sample_offense_frequency     A B C D
Q4 vw_place_patterns_by_poverty    A B C     E
Q5 vw_district_victim_entries      A B C D
Q6 vw_sample_start_months            B C
Q7 vw_city_offense_diversity        A B C D
Q8 vw_zip_timestamp_quality        A   C
TOTAL: 8 views; 7 with joins; 7 filtered; 7 aggregated;
       3 use the link table and both source tables; 2 use subqueries.

These are query definitions, not evidence of successful execution or
completed backup restoration. Test against your database before submission.
Use the exact submission filename convention specified on Canvas.
*/

USE mydb;

/*
Q1 - ZIP-level poverty and annual reported-offense comparison.
Lists each matched selected ZIP's poverty percentage and 2022 annual
offense total. Dynamically calculates offenses per 1,000 members of the
2024 ACS poverty universe. This does NOT use the 100-incident sample.
Missing/invalid poverty counts remain NULL in calculated outputs.
Requirements: A, B.
*/
CREATE VIEW vw_zip_poverty_offense_index AS
SELECT z.zip_code,
       a.data_year AS crime_year,
       p.data_year AS poverty_estimate_year,
       p.poverty_universe_population,
       p.population_below_poverty,
       CASE
           WHEN p.poverty_universe_population > 0
            AND p.population_below_poverty >= 0
            AND p.population_below_poverty <= p.poverty_universe_population
           THEN ROUND(100.0 * p.population_below_poverty
                      / p.poverty_universe_population, 2)
       END AS poverty_percentage,
       a.total_reported_offenses AS annual_reported_offenses,
       CASE
           WHEN p.poverty_universe_population > 0
            AND a.total_reported_offenses >= 0
           THEN ROUND(1000.0 * a.total_reported_offenses
                      / p.poverty_universe_population, 2)
       END AS offenses_per_1000_acs_universe
FROM zip_codes AS z
JOIN poverty_statistics AS p ON z.zip_code = p.zip_code
JOIN annual_offense_statistics AS a ON z.zip_code = a.zip_code
WHERE p.data_year = 2024
  AND a.data_year = 2022;

/*
Q2 - Compare the five highest- and five lowest-poverty selected ZIPs.
The derived-table subquery ranks valid ZIPs by unrounded poverty percent;
ZIP code breaks ties reproducibly. Aggregates annual offenses and the ACS
poverty-universe denominator within each group; ratios use summed counts,
not the unweighted average of ZIP-level ratios. Requires at least 10
eligible matched ZIPs so the two five-ZIP groups do not overlap.
Requirements: A, B, C, E.
*/
CREATE VIEW vw_poverty_extremes_comparison AS
SELECT CASE
           WHEN ranked.high_rank <= 5 THEN 'Five highest-poverty ZIPs'
           ELSE 'Five lowest-poverty ZIPs'
       END AS poverty_group,
       COUNT(ranked.zip_code) AS zip_count,
       ROUND(AVG(ranked.poverty_percentage), 2)
           AS mean_zip_poverty_percentage,
       ROUND(100.0 * SUM(ranked.population_below_poverty)
             / NULLIF(SUM(ranked.poverty_universe_population), 0), 2)
           AS combined_poverty_percentage,
       SUM(ranked.annual_reported_offenses) AS annual_reported_offenses,
       SUM(ranked.poverty_universe_population) AS acs_poverty_universe,
       ROUND(1000.0 * SUM(ranked.annual_reported_offenses)
             / NULLIF(SUM(ranked.poverty_universe_population), 0), 2)
           AS offenses_per_1000_acs_universe
FROM (
    SELECT z.zip_code,
           p.population_below_poverty,
           p.poverty_universe_population,
           a.total_reported_offenses AS annual_reported_offenses,
           100.0 * p.population_below_poverty
               / p.poverty_universe_population AS poverty_percentage,
           ROW_NUMBER() OVER (
               ORDER BY 1.0 * p.population_below_poverty
                        / p.poverty_universe_population DESC, z.zip_code
           ) AS high_rank,
           ROW_NUMBER() OVER (
               ORDER BY 1.0 * p.population_below_poverty
                        / p.poverty_universe_population ASC, z.zip_code DESC
           ) AS low_rank,
           COUNT(z.zip_code) OVER () AS eligible_zip_count
    FROM zip_codes AS z
    JOIN poverty_statistics AS p ON z.zip_code = p.zip_code
    JOIN annual_offense_statistics AS a ON z.zip_code = a.zip_code
    WHERE p.data_year = 2024
      AND a.data_year = 2022
      AND p.poverty_universe_population > 0
      AND p.population_below_poverty >= 0
      AND p.population_below_poverty <= p.poverty_universe_population
      AND a.total_reported_offenses >= 0
) AS ranked
WHERE ranked.eligible_zip_count >= 10
  AND (ranked.high_rank <= 5 OR ranked.low_rank <= 5)
GROUP BY poverty_group;

/*
Q3 - Most frequent detailed offense classifications in the incident sample.
Joins incident_offenses to BOTH incident and crime_types. Counts distinct
sampled incidents per offense code, not annual crime totals. An incident
with multiple offenses can appear in more than one classification.
Requirements: A, B, C, D.
*/
CREATE VIEW vw_sample_offense_frequency AS
SELECT c.offense_code,
       c.crime_name_1,
       c.crime_name_2,
       c.crime_name_3,
       COUNT(DISTINCT i.incident_id) AS sampled_incident_count
FROM incident AS i
JOIN incident_offenses AS io ON i.incident_id = io.incident_id
JOIN crime_types AS c ON io.offense_code = c.offense_code
WHERE i.start_datetime >= '2022-01-01'
  AND i.start_datetime < '2023-01-01'
GROUP BY c.offense_code, c.crime_name_1, c.crime_name_2, c.crime_name_3;

/*
Q4 - Place-type patterns above/below the selected ZIPs' mean poverty level.
A scalar subquery calculates the unweighted mean ZIP poverty percentage
for valid 2024 records. Classifies incident locations relative to that
threshold, then counts sampled incidents by poverty group and place type.
The threshold describes these selected ZIPs, NOT a countywide average.
These are sample counts, not population-adjusted place-type risks.
Requirements: A, B, C, E.
*/
CREATE VIEW vw_place_patterns_by_poverty AS
SELECT CASE
           WHEN 100.0 * p.population_below_poverty
                / p.poverty_universe_population >= (
               SELECT AVG(100.0 * p2.population_below_poverty
                          / p2.poverty_universe_population)
               FROM poverty_statistics AS p2
               JOIN zip_codes AS z2 ON p2.zip_code = z2.zip_code
               WHERE p2.data_year = 2024
                 AND p2.poverty_universe_population > 0
                 AND p2.population_below_poverty >= 0
                 AND p2.population_below_poverty <= p2.poverty_universe_population
           ) THEN 'At or above selected-ZIP mean'
           ELSE 'Below selected-ZIP mean'
       END AS poverty_group,
       pt.place_type_id,
       pt.place_description,
       COUNT(DISTINCT i.incident_id) AS sampled_incident_count
FROM zip_codes AS z
JOIN poverty_statistics AS p ON z.zip_code = p.zip_code
JOIN locations AS l ON z.zip_code = l.zip_code
JOIN place_types AS pt ON l.place_type_id = pt.place_type_id
JOIN incident AS i ON l.location_id = i.location_id
WHERE p.data_year = 2024
  AND p.poverty_universe_population > 0
  AND p.population_below_poverty >= 0
  AND p.population_below_poverty <= p.poverty_universe_population
  AND i.start_datetime >= '2022-01-01'
  AND i.start_datetime < '2023-01-01'
GROUP BY poverty_group, pt.place_type_id, pt.place_description;

/*
Q5 - Recorded victim entries and missing victim counts by police district.
Summarizes linked offense records, observed victim entries, and their
average per offense record with a known count. NULLs remain unknown;
SUM/AVG do not turn them into zero. Totals are NOT unique victims and
may double-count people across offense classifications or incidents.
Unlike Q3's offense-frequency question, this assesses recorded victim
entries and the completeness of that measure across districts.
Requirements: A, B, C, D.
*/
CREATE VIEW vw_district_victim_entries AS
SELECT i.police_district_name,
       COUNT(DISTINCT i.incident_id) AS sampled_incident_count,
       COUNT(io.offense_code) AS linked_offense_count,
       COUNT(io.victim_count) AS offense_records_with_known_victims,
       SUM(CASE WHEN io.victim_count IS NULL THEN 1 ELSE 0 END)
           AS offense_records_missing_victims,
       SUM(io.victim_count) AS recorded_victim_entries,
       ROUND(AVG(io.victim_count), 2) AS mean_victims_per_known_offense
FROM incident AS i
JOIN incident_offenses AS io ON i.incident_id = io.incident_id
JOIN crime_types AS c ON io.offense_code = c.offense_code
WHERE i.start_datetime >= '2022-01-01'
  AND i.start_datetime < '2023-01-01'
GROUP BY i.police_district_name;

/*
Q6 - Start-month distribution of the selected incident sample.
Shows which 2022 months appear in the loaded sample, with incident and
distinct-location counts. Missing/out-of-year starts are excluded.
This diagnoses the sample's temporal coverage; earliest-record sampling
means it CANNOT establish countywide seasonality or monthly crime rates.
Requirements: B, C.
*/
CREATE VIEW vw_sample_start_months AS
SELECT DATE_FORMAT(i.start_datetime, '%Y-%m') AS incident_month,
       COUNT(i.incident_id) AS sampled_incident_count,
       COUNT(DISTINCT i.location_id) AS distinct_sampled_locations
FROM incident AS i
WHERE i.start_datetime >= '2022-01-01'
  AND i.start_datetime < '2023-01-01'
GROUP BY DATE_FORMAT(i.start_datetime, '%Y-%m');

/*
Q7 - City-level geographic coverage and offense diversity of the sample.
Counts distinct incidents, locations, ZIPs, and offense classifications
by recorded city. DISTINCT prevents multiple offense links from inflating
incident/location/ZIP counts. LEFT JOINs retain incidents without an
offense link; a NULL city is retained as an unknown group.
These are sample-coverage/diversity measures, not city crime rankings.
Requirements: A, B, C, D.
*/
CREATE VIEW vw_city_offense_diversity AS
SELECT l.city,
       COUNT(DISTINCT i.incident_id) AS sampled_incident_count,
       COUNT(DISTINCT l.location_id) AS distinct_sampled_locations,
       COUNT(DISTINCT l.zip_code) AS represented_zip_count,
       COUNT(DISTINCT c.offense_code) AS distinct_offense_classifications
FROM incident AS i
JOIN locations AS l ON i.location_id = l.location_id
LEFT JOIN incident_offenses AS io ON i.incident_id = io.incident_id
LEFT JOIN crime_types AS c ON io.offense_code = c.offense_code
WHERE i.start_datetime >= '2022-01-01'
  AND i.start_datetime < '2023-01-01'
GROUP BY l.city;

/*
Q8 - Timestamp completeness and chronological consistency by selected ZIP.
Audits ALL loaded sample incidents, including missing start dates, so a
date filter does not hide the missing information being measured.
LEFT JOINs retain selected ZIPs with no incidents. A completeness percent
is NULL when no incidents exist, rather than an invented zero percent.
End-before-start flags require review; they are not response-time measures.
Requirements: A, C.
*/
CREATE VIEW vw_zip_timestamp_quality AS
SELECT z.zip_code,
       COUNT(i.incident_id) AS sampled_incident_count,
       SUM(CASE WHEN i.incident_id IS NOT NULL
                     AND i.start_datetime IS NULL THEN 1 ELSE 0 END)
           AS missing_start_count,
       SUM(CASE WHEN i.incident_id IS NOT NULL
                     AND i.end_datetime IS NULL THEN 1 ELSE 0 END)
           AS missing_end_count,
       SUM(CASE WHEN i.incident_id IS NOT NULL
                     AND i.dispatch_datetime IS NULL THEN 1 ELSE 0 END)
           AS missing_dispatch_count,
       SUM(CASE WHEN i.end_datetime < i.start_datetime THEN 1 ELSE 0 END)
           AS end_before_start_count,
       ROUND(100.0 * COUNT(i.start_datetime)
             / NULLIF(COUNT(i.incident_id), 0), 2)
           AS start_datetime_complete_percentage
FROM zip_codes AS z
LEFT JOIN locations AS l ON z.zip_code = l.zip_code
LEFT JOIN incident AS i ON l.location_id = i.location_id
GROUP BY z.zip_code;

