# Query examples

Open a built database with DuckDB:

```bash
duckdb ons-onspd.duckdb
```

Postcode databases include map geometry. Load DuckDB's Spatial extension before using map functions:

```sql
LOAD spatial;
```

## Find a UPRN

In a database built with NSUL:

```sql
SELECT uprn, postcode, easting, northing,
       country_code, country_name,
       lower_super_output_area_21_code,
       lower_super_output_area_21_name
FROM vw_uprns
WHERE uprn = 100000000001;
```

## Find a postcode

```sql
SELECT postcode, date_of_termination,
       local_authority_district_code, local_authority_district_name,
       ward_code, ward_name, easting, northing,
       country_code, country_name, region_code, region_name,
       lower_super_output_area_21_code,
       middle_super_output_area_21_code,
       longitude, latitude, geometry
FROM vw_postcodes
WHERE replace(postcode, ' ', '') = 'BA151DS';
```

The view contains the geographies enabled in `mappings.json`. See [configuration](configuration.md) to add or remove fields.

## Find a postcode near a point

Postcode coordinates are approximate, so this finds a nearby postcode, not necessarily the nearest property. The example excludes postcodes that have ended and searches in a small area around the input point:

```sql
SELECT st_distance(ST_Point(-2.250, 51.346), geometry) AS distance,
       postcode, local_authority_district_code,
       local_authority_district_name, country_code, country_name,
       longitude, latitude
FROM vw_postcodes
WHERE ST_Within(geometry, ST_Buffer(ST_Point(-2.250, 51.346), 0.01))
  AND date_of_termination IS NULL
ORDER BY distance
LIMIT 1;
```

## Find several postcodes

```sql
SELECT postcode, local_authority_district_code,
       local_authority_district_name, country_code, country_name
FROM vw_postcodes
WHERE replace(postcode, ' ', '') IN ('BA151DS', 'BA151DT');
```

Name lookups do not remove records. When no name is available for a code, the view returns the record with an empty name.
