#!/bin/bash
set -euo pipefail

repository=$(cd "$(dirname "$0")/.." && pwd)
workspace=$(mktemp -d)
trap 'rm -rf "$workspace"' EXIT
cp "$repository/createdb.sh" "$repository"/load_*.sql "$workspace/"
cp "$repository/mapping.py" "$repository/mappings.json" "$workspace/"
cp -R "$repository/schema" "$workspace/"
mkdir -p "$workspace/data/lookups/onspd" "$workspace/data/lookups/nsul" \
    "$workspace/data/prepared" "$workspace/data/downloads"
cd "$workspace"
cp mappings.json minimal-mappings.json
python3 - <<'PY'
import json

with open('mappings.json') as mapping_file:
    config = json.load(mapping_file)
for lookup in config['lookups'].values():
    lookup['enabled'] = True
for dataset in config['datasets'].values():
    for field in dataset['fields']:
        field['enabled'] = True
with open('mappings.json', 'w') as mapping_file:
    json.dump(config, mapping_file)
PY

for schema_file in schema/*.sql; do
    schema_name=${schema_file##*/}
    schema_name=${schema_name%.sql}
    definition=$(head -n 1 "$schema_file")
    case "$schema_name" in
        vw_*)
            [[ "$definition" == "CREATE VIEW $schema_name AS" ]]
            [[ $(grep -c '^CREATE ' "$schema_file") -eq 1 ]]
            ;;
        tbl_*_indexes)
            table=${schema_name#tbl_}
            table=${table%_indexes}
            grep -q '^CREATE INDEX ' "$schema_file"
            while IFS= read -r definition || [[ -n "$definition" ]]; do
                [[ -z "$definition" || "$definition" == "CREATE INDEX "*" ON $table USING "* ]]
            done < "$schema_file"
            ;;
        tbl_*)
            [[ "$definition" == "CREATE TABLE ${schema_name#tbl_} (" ]]
            [[ $(grep -c '^CREATE ' "$schema_file") -eq 1 ]]
            ;;
        *) printf 'Unexpected schema filename: %s\n' "$schema_file" >&2; exit 1 ;;
    esac
done

duckdb -bail -f "$repository/tests/sql/build-fixtures.sql"

# Purpose: Check that a SQL expression is true in a built database.
# Arguments: Database path and SQL expression that returns true when the check passes.
# Output: Prints the SQL check result; exits on a failed assertion.
assert_sql() {
    duckdb -bail -noheader -list "$1" -c "LOAD spatial; SELECT CASE WHEN ($2) THEN true ELSE error('Assertion failed: $1') END;"
}

for dataset in onspd nsul all; do
    if [[ "$dataset" == nsul ]]; then
        mv data/lookups/onspd hidden-onspd-lookups
    fi
    for geographies in false true; do
        options=(--dataset "$dataset")
        if "$geographies"; then options+=(--with-boundaries); fi
        output=$dataset-$geographies.duckdb
        bash createdb.sh "${options[@]}" --output "$output"
        assert_sql "$output" "WITH view_columns AS (
            SELECT table_name, column_name,
                lag(column_name) OVER (PARTITION BY table_name ORDER BY ordinal_position) AS previous_column
            FROM information_schema.columns
            WHERE table_name IN ('vw_postcodes', 'vw_uprns')
        ) SELECT count(*) = 0 FROM view_columns
        WHERE ends_with(column_name, '_name') AND previous_column IS DISTINCT FROM CASE column_name
            WHEN 'built_up_area_name' THEN 'built_up_area_24_code'
            WHEN 'rural_urban_21_name' THEN 'rural_urban_21_indicator'
            WHEN 'output_area_classification_21_name' THEN 'output_area_classification_21_indicator'
            WHEN 'output_area_classification_21_group_name' THEN 'output_area_classification_21_name'
            WHEN 'output_area_classification_21_supergroup_name' THEN 'output_area_classification_21_group_name'
            ELSE regexp_replace(column_name, '_name$', '_code') END"
        case "$dataset" in
            onspd) expected_tables=10 ;;
            nsul) expected_tables=21 ;;
            all) expected_tables=23 ;;
        esac
        if "$geographies"; then expected_tables=$((expected_tables + 2)); fi
        assert_sql "$output" "SELECT count(*) = $expected_tables FROM information_schema.tables WHERE table_type = 'BASE TABLE'"
        assert_sql "$output" "SELECT count(*) = 0 FROM information_schema.tables WHERE table_name IN ('postcode', 'nsul', 'vw_nsul', 'nsul_geography_lookup')"
        if [[ "$dataset" != nsul ]]; then
            assert_sql "$output" "SELECT count(*) = 1 FROM vw_postcodes WHERE postcode = 'BA151DS' AND country_name = 'England'"
            assert_sql "$output" "SELECT count(*) = 1 FROM vw_postcodes WHERE postcode = 'BA152DS' AND country_name IS NULL AND county_name IS NULL AND county_electoral_division_name IS NULL AND local_authority_district_name IS NULL AND ward_name IS NULL AND region_name IS NULL AND rural_urban_11_name IS NULL AND westminster_parliamentary_constituency_name IS NULL AND built_up_area_name IS NULL"
            assert_sql "$output" "SELECT count(*) = 2 FROM vw_postcodes"
            assert_sql "$output" "SELECT count(*) = 1 FROM duckdb_indexes() WHERE index_name = 'postcodes_geom_idx'"
            assert_sql "$output" "SELECT count(*) = 1 FROM postcodes WHERE postcode = 'BA151DS' AND ST_X(geometry) = longitude AND ST_Y(geometry) = latitude"
        else
            assert_sql "$output" "SELECT count(*) = 0 FROM information_schema.tables WHERE table_name = 'postcodes'"
        fi
        if [[ "$dataset" != onspd ]]; then
            expected_country=England
            if [[ "$dataset" == nsul ]]; then expected_country='England (NSUL)'; fi
            assert_sql "$output" "SELECT count(*) = 1 FROM vw_uprns WHERE uprn = 100000000001 AND postcode = 'BA151DS' AND easting = 492209.5 AND index_multiple_deprivation_rank = 28788 AND country_name = '$expected_country'"
            assert_sql "$output" "SELECT count(*) = 2 AND count(DISTINCT code) = 2 FROM country"
            assert_sql "$output" "SELECT count(*) = 1 FROM country WHERE code = 'W92000004' AND name = 'Wales'"
            assert_sql "$output" "SELECT count(*) = 1 FROM vw_uprns WHERE health_area_name = 'Test health area' AND european_electoral_region_name = 'Test electoral region' AND travel_to_work_area_name = 'Test travel area' AND international_territorial_level_name = 'Test ITL area' AND lower_super_output_area_21_name = 'Test LSOA' AND middle_super_output_area_21_name = 'Test MSOA' AND sub_integrated_care_board_name = 'Test sub-ICB' AND rural_urban_21_name = 'Test rural classification' AND output_area_classification_21_name = 'Test OAC subgroup' AND output_area_classification_21_group_name = 'Test OAC group' AND output_area_classification_21_supergroup_name = 'Test OAC supergroup' AND police_force_area_name = 'Test police force' AND national_park_name IS NULL AND local_enterprise_partnership_1_name IS NULL"
            assert_sql "$output" "SELECT count(*) = 1 FROM health_area WHERE code = 'E38000001' AND name = 'Test health area'"
            assert_sql "$output" "SELECT count(*) = 1 FROM travel_to_work_area WHERE code = 'E30000001' AND name = 'Test travel area'"
            if [[ "$dataset" == nsul ]]; then
                assert_sql "$output" "SELECT count(*) = 1 FROM vw_uprns WHERE county_name IS NULL"
                assert_sql "$output" "SELECT count(*) = 0 FROM information_schema.tables WHERE table_name = 'rural_urban_11_indicator'"
            else
                assert_sql "$output" "SELECT count(*) = 1 FROM vw_uprns WHERE county_name = 'England (UA/MD/LB)'"
            fi
            assert_sql "$output" "(SELECT data_type = 'UBIGINT' FROM information_schema.columns WHERE table_name = 'uprns' AND column_name = 'uprn') AND (SELECT data_type = 'DOUBLE' FROM information_schema.columns WHERE table_name = 'uprns' AND column_name = 'easting') AND (SELECT data_type = 'INTEGER' FROM information_schema.columns WHERE table_name = 'uprns' AND column_name = 'index_multiple_deprivation_rank')"
        else
            assert_sql "$output" "SELECT count(*) = 0 FROM information_schema.tables WHERE table_name = 'uprns'"
            assert_sql "$output" "SELECT count(*) = 0 FROM information_schema.tables WHERE table_name IN ('health_area', 'travel_to_work_area', 'rural_urban_21_indicator', 'output_area_classification_21')"
        fi
        if "$geographies"; then
            assert_sql "$output" "SELECT count(*) = 1 FROM lower_super_output_area WHERE code = 'E01034532' AND ST_Contains(geometry, ST_Point(-2.25, 51.35))"
            assert_sql "$output" "SELECT count(*) = 1 FROM middle_super_output_area WHERE code = 'E02006682'"
            assert_sql "$output" "SELECT count(*) = 2 FROM duckdb_indexes() WHERE index_name IN ('lsoa_geom_idx', 'msoa_geom_idx')"
        else
            assert_sql "$output" "SELECT count(*) = 0 FROM information_schema.tables WHERE table_name IN ('lower_super_output_area', 'middle_super_output_area')"
        fi
    done
    if [[ "$dataset" == nsul ]]; then
        mv hidden-onspd-lookups data/lookups/onspd
    fi
done

cp data/prepared/onspd.parquet data/custom-postcodes.parquet
cp -R data/lookups/onspd data/custom-onspd-lookups
duckdb -bail -c "COPY (SELECT pcds, doterm, cty25cd, ced25cd,
    lad25cd, wd25cd, east1m, north1m,
    ctry25cd, rgn25cd, pcon24cd, oa11cd,
    lsoa11cd, msoa11cd, bua24cd, ruc11ind,
    imd20ind, oa21cd, lsoa21cd, msoa21cd,
    lat, long FROM read_parquet('data/prepared/onspd.parquet')) TO 'data/custom-postcodes.csv' (HEADER);"
mv data/prepared/onspd.parquet data/default-postcodes.parquet
bash createdb.sh --onspd-file data/custom-postcodes.parquet --onspd-lookups-dir data/custom-onspd-lookups --output custom-postcodes.duckdb
assert_sql custom-postcodes.duckdb "SELECT count(*) = 1 FROM postcodes WHERE postcode = 'BA151DS'"
bash createdb.sh --onspd-file data/custom-postcodes.csv --output custom-postcodes-csv.duckdb
assert_sql custom-postcodes-csv.duckdb "SELECT count(*) = 1 FROM postcodes WHERE postcode = 'BA151DS'"
mv data/default-postcodes.parquet data/prepared/onspd.parquet
if bash createdb.sh --onspd-file data/missing.parquet --output missing-postcodes.duckdb; then exit 1; fi
[[ ! -e missing-postcodes.duckdb ]]

bash createdb.sh --dataset nsul --nsul-file data/prepared/nsul.parquet
[[ -f ons-nsul.duckdb ]]
assert_sql ons-nsul.duckdb 'SELECT count(*) = 1 FROM uprns'
cp -R data/lookups/nsul data/custom-nsul-lookups
bash createdb.sh --dataset nsul --nsul-file data/downloads/nsul.csv --nsul-lookups-dir data/custom-nsul-lookups --output nsul-csv.duckdb
assert_sql nsul-csv.duckdb "SELECT count(*) = 1 FROM uprns WHERE postcode = 'BA151DS'"
if bash createdb.sh --dataset nsul; then exit 1; fi
assert_sql ons-nsul.duckdb 'SELECT count(*) = 1 FROM uprns'
if bash createdb.sh --dataset invalid; then exit 1; fi
if bash createdb.sh --output; then exit 1; fi
if bash createdb.sh --dataset nsul --nsul-file missing.csv --output missing.duckdb; then exit 1; fi
[[ ! -e missing.duckdb ]]

duckdb -bail -c "COPY (SELECT 'bad-uprn' AS uprn, gridgb1e, gridgb1n, pcds,
    oa21cd, cty26cd, ced25cd, lad26cd,
    wd26cd, hlth19cd, ctry26cd, rgn26cd,
    pcon24cd, eer20cd, ttwa15cd, itl25cd,
    npark16cd, lsoa21cd, msoa21cd, wz11cd,
    sicbl26cd, bua24cd, buasd11cd, ruc21ind,
    oac21ind, lep21cd1, lep21cd2, pfa23cd,
    imd25ind FROM read_csv('data/downloads/nsul.csv', all_varchar = true) LIMIT 1) TO 'data/invalid.csv' (HEADER);"
if bash createdb.sh --dataset nsul --nsul-file data/invalid.csv --output invalid.duckdb; then exit 1; fi
[[ ! -e invalid.duckdb ]]
duckdb -bail -c "COPY (WITH one_row AS (SELECT uprn, gridgb1e, gridgb1n, pcds,
    oa21cd, cty26cd, ced25cd, lad26cd,
    wd26cd, hlth19cd, ctry26cd, rgn26cd,
    pcon24cd, eer20cd, ttwa15cd, itl25cd,
    npark16cd, lsoa21cd, msoa21cd, wz11cd,
    sicbl26cd, bua24cd, buasd11cd, ruc21ind,
    oac21ind, lep21cd1, lep21cd2, pfa23cd,
    imd25ind FROM read_csv('data/downloads/nsul.csv', all_varchar = true) LIMIT 1) SELECT uprn, gridgb1e, gridgb1n, pcds,
    oa21cd, cty26cd, ced25cd, lad26cd,
    wd26cd, hlth19cd, ctry26cd, rgn26cd,
    pcon24cd, eer20cd, ttwa15cd, itl25cd,
    npark16cd, lsoa21cd, msoa21cd, wz11cd,
    sicbl26cd, bua24cd, buasd11cd, ruc21ind,
    oac21ind, lep21cd1, lep21cd2, pfa23cd,
    imd25ind FROM one_row UNION ALL SELECT uprn, gridgb1e, gridgb1n, pcds,
    oa21cd, cty26cd, ced25cd, lad26cd,
    wd26cd, hlth19cd, ctry26cd, rgn26cd,
    pcon24cd, eer20cd, ttwa15cd, itl25cd,
    npark16cd, lsoa21cd, msoa21cd, wz11cd,
    sicbl26cd, bua24cd, buasd11cd, ruc21ind,
    oac21ind, lep21cd1, lep21cd2, pfa23cd,
    imd25ind FROM one_row) TO 'data/duplicate.csv' (HEADER);"
if bash createdb.sh --dataset nsul --nsul-file data/duplicate.csv --output duplicate.duckdb; then exit 1; fi
[[ ! -e duplicate.duckdb ]]

bash createdb.sh
[[ -f ons-onspd.duckdb ]]
assert_sql ons-onspd.duckdb 'SELECT count(*) = 2 FROM postcodes'
bash createdb.sh --dataset all
assert_sql ons-all.duckdb 'SELECT count(*) = 1 FROM uprns'
bash createdb.sh --dataset onspd --with-boundaries
bash createdb.sh --dataset nsul --with-boundaries
bash createdb.sh --dataset all --with-boundaries
assert_sql ons-all-boundaries.duckdb 'SELECT count(*) = 1 FROM uprns'
assert_sql ons-all-boundaries.duckdb 'SELECT count(*) = 2 FROM postcodes'
for dataset in onspd nsul all; do
    [[ -f "ons-$dataset.duckdb" && -f "ons-$dataset-boundaries.duckdb" ]]
done

rm data/prepared/lsoas.parquet
if bash createdb.sh --dataset nsul --with-boundaries --output missing-boundary.duckdb; then exit 1; fi
[[ ! -e missing-boundary.duckdb ]]

if bash createdb.sh --dataset nsul --nsul-lookups-dir data/missing-lookups --output missing-lookups.duckdb; then exit 1; fi
[[ ! -e missing-lookups.duckdb ]]

rm data/custom-nsul-lookups/health_area.parquet
if bash createdb.sh --dataset nsul --nsul-lookups-dir data/custom-nsul-lookups --output incomplete-lookups.duckdb; then exit 1; fi
[[ ! -e incomplete-lookups.duckdb ]]
rm data/custom-onspd-lookups/country.parquet
if bash createdb.sh --onspd-lookups-dir data/custom-onspd-lookups --output incomplete-onspd-lookups.duckdb; then exit 1; fi
[[ ! -e incomplete-onspd-lookups.duckdb ]]

printf 'All build profile tests passed.\n'

bash createdb.sh --dataset all --config minimal-mappings.json --output minimal.duckdb
assert_sql minimal.duckdb "SELECT count(*) = 8 FROM information_schema.tables WHERE table_type = 'BASE TABLE'"
assert_sql minimal.duckdb "SELECT count(*) = 10 FROM information_schema.columns WHERE table_name = 'uprns'"
assert_sql minimal.duckdb "SELECT count(*) = 0 FROM information_schema.columns WHERE table_name IN ('uprns', 'postcodes') AND column_name IN ('county_code', 'output_area_11_code', 'health_area_code', 'index_multiple_deprivation_rank')"
assert_sql minimal.duckdb "SELECT count(*) = 1 FROM vw_uprns WHERE country_name = 'England' AND lower_super_output_area_21_name = 'Test LSOA'"

python3 - <<'PY'
import json

with open('minimal-mappings.json') as mapping_file:
    config = json.load(mapping_file)
for geography, lookup in config['lookups'].items():
    lookup['enabled'] = geography == 'country'
config['lookups']['country']['table'] = 'nation'
for field in config['datasets']['nsul']['fields']:
    if field.get('lookup') == 'country':
        field['column'] = 'national_code'
        field['name_column'] = 'national_name'
with open('custom-mappings.json', 'w') as mapping_file:
    json.dump(config, mapping_file)
config['lookups']['country']['enabled'] = False
with open('no-lookups.json', 'w') as mapping_file:
    json.dump(config, mapping_file)
PY
mkdir data/selected-lookups
cp data/lookups/nsul/country.parquet data/selected-lookups/nation.parquet
duckdb -bail -c "COPY (SELECT '100000000001' AS uprn, 'BA15 1DS' AS pcds, 1 AS gridgb1e, 2 AS gridgb1n, 'E92000001' AS ctry26cd) TO 'data/minimal.csv' (HEADER);"
bash createdb.sh --dataset nsul --config custom-mappings.json --nsul-file data/minimal.csv --nsul-lookups-dir data/selected-lookups --output custom-mappings.duckdb
assert_sql custom-mappings.duckdb "SELECT count(*) = 1 FROM vw_uprns WHERE national_code = 'E92000001' AND national_name = 'England (NSUL)'"
assert_sql custom-mappings.duckdb "SELECT count(*) = 2 FROM information_schema.tables WHERE table_type = 'BASE TABLE'"
bash createdb.sh --dataset nsul --config no-lookups.json --nsul-file data/minimal.csv --nsul-lookups-dir missing --output no-lookups.duckdb
assert_sql no-lookups.duckdb "SELECT count(*) = 1 FROM information_schema.tables WHERE table_type = 'BASE TABLE'"
assert_sql no-lookups.duckdb "SELECT count(*) = 4 FROM information_schema.columns WHERE table_name = 'uprns'"
printf 'All configurable mapping tests passed.\n'