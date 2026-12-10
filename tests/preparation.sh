#!/bin/bash
set -euo pipefail

repository=$(cd "$(dirname "$0")/.." && pwd)
workspace=$(mktemp -d)
trap 'rm -rf "$workspace"' EXIT
cp "$repository/download.sh" "$repository/process.sh" "$workspace/"
cp "$repository/createdb.sh" "$repository"/load_*.sql "$workspace/"
cp "$repository/mapping.py" "$repository/mappings.json" "$workspace/"
cp "$repository/mappings.json" "$workspace/minimal-mappings.json"
python3 - "$workspace/mappings.json" <<'PY'
import json
import sys

with open(sys.argv[1]) as mapping_file:
    config = json.load(mapping_file)
for lookup in config['lookups'].values():
    lookup['enabled'] = True
for dataset in config['datasets'].values():
    for field in dataset['fields']:
        field['enabled'] = True
with open(sys.argv[1], 'w') as mapping_file:
    json.dump(config, mapping_file)
PY
cp -R "$repository/schema" "$workspace/"
mkdir -p "$workspace/source/Data/multi_csv" "$workspace/source/Documents"
cd "$workspace/source"
# Purpose: Write one synthetic NSUL record to a fixture CSV.
# Arguments: UPRN, LSOA code, MSOA code, output path, optional country code, optional rural class.
# Output: Creates a CSV fixture with the requested record.
write_nsul_fixture() {
    printf '%s\n%s\n' \
        'UPRN,GRIDGB1E,GRIDGB1N,PCDS,OA21CD,CTY26CD,CED25CD,LAD26CD,WD26CD,HLTH19CD,CTRY26CD,RGN26CD,PCON24CD,EER20CD,TTWA15CD,ITL25CD,NPARK16CD,LSOA21CD,MSOA21CD,WZ11CD,SICBL26CD,BUA24CD,BUASD11CD,RUC21IND,OAC21IND,LEP21CD1,LEP21CD2,PFA23CD,IMD25IND' \
        "$1,492209.5,240804.25,BA15 1DS,E00163467,E99999999,E99999999,E06000054,E05013407,E38000001,${5:-E92000001},E12000009,E14001356,E30000001,E30000001,E06000054,,${2},${3},,E38000001,E63012462,E34000001,${6:-C1},A1,,,E23000026,28788" \
        > "$4"
}
write_nsul_fixture 100000000001 E01034532 E02006682 nsul.csv
duckdb -bail -f "$repository/tests/sql/nsul-fixture-parquet.sql"
printf '%s\n' \
    'pcds,doterm,cty26cd,ced25cd,lad26cd,wd26cd,east1m,north1m,ctry26cd,rgn26cd,pcon24cd,oa11cd,lsoa11cd,msoa11cd,bua24cd,ruc11ind,imd25ind,oa21cd,lsoa21cd,msoa21cd,lat,long' \
    'BA15 1DS,,E99999999,E99999999,E06000054,E05013407,382678,160818,E92000001,E12000009,E14001356,E00163467,E01032050,E02006682,E63012462,D1,27325,E00163467,E01034532,E02006682,51.346176,-2.250094' \
    > Data/multi_csv/ONSPD_AUG_2026_UK_AB.csv
printf '%s\n' \
    'pcds,doterm,cty26cd,ced25cd,lad26cd,wd26cd,east1m,north1m,ctry26cd,rgn26cd,pcon24cd,oa11cd,lsoa11cd,msoa11cd,bua24cd,ruc11ind,imd25ind,oa21cd,lsoa21cd,msoa21cd,lat,long' \
    'BA15 2DS,,E99999999,E99999999,E06000054,E05013407,382679,160819,E92000001,E12000009,E14001356,E00163468,E01032051,E02006683,E63012462,D1,27326,E00163468,E01000001,E02000001,51.347176,-2.251094' \
    > Data/multi_csv/ONSPD_AUG_2026_UK_BA.csv
while IFS='|' read -r member header row; do
    printf '%s\n%s\n' "$header" "$row" > "Documents/$member.csv"
done <<'LOOKUPS'
BUA Built Up Area names and codes UK|BUA24CD,BUA24NM|E63012462,Bradford-on-Avon
CTRY Country names and codes UK|CTRY25CD,CTRY25NM|E92000001,England
CTY County names and codes UK|CTY25CD,CTY25NM|E99999999,(pseudo) England (UA/MD/LB)
CED County Electoral Division names and codes UK|CED25CD,CED25NM|E99999999,Not applicable
LAD Local Authority District names and codes UK|LAD25CD,LAD25NM|E06000054,Wiltshire
RGN Region names and codes UK|RGN25CD,RGN25NM|E12000009,South West
RUC11 Rural Urban (2011) Indicator names and codes UK|RU11IND,RU11NM|D1,Rural town and fringe
PCON Westminster Parliamentary Constituency names and codes UK|PCON24CD,PCON24NM|E14001356,Melksham and Devizes
LOOKUPS
printf 'S92000003,Scotland\n' >> 'Documents/CTRY Country names and codes UK.csv'
printf 'WD26CD,WD26NM\nE05013407,Bradford-on-Avon South\n' > 'Documents/WD Ward names and codes UK as at 05_26.csv'
zip -q -r postcodes.zip Data Documents
cp Data/multi_csv/ONSPD_AUG_2026_UK_AB.csv Data/ONSPD_TEST.csv
zip -q -r postcodes-single.zip Data/ONSPD_TEST.csv Documents
zip -q nsul-no-lookups.zip nsul.csv
while IFS='|' read -r member header row; do
    printf '%s\n%s\n' "$header" "$row" > "Documents/$member.csv"
done <<'NSUL_LOOKUPS'
HLTH_names and codes UK|HLTHAUCD,HLTHAUNM|E38000001,Test health area
EER names and codes UK|EER10CD,EER10NM|E30000001,Test electoral region
TTWA_names and codes UK|TTWA11CD,TTWA11NM|E30000001,Test travel area
ITL125_ITL225_ITL325_LAU125_LAD24_UK_LU|ITL325CD,ITL325NM,LAU125CD,LAU125NM|TLK15,Test ITL3 area,E06000054,Test LAU1 area
NPARK_National Park names and codes GB|NPARK16CD,NPARK16NM|E26000001,Test national park
LSOA21 2021 LSOA names and codes EW|LSOA21CD,LSOA21NM|E01034532,Test LSOA
LSOA21 2022 DZ names and codes SC|DZ22CD,DZ22NM|S01000001,Test Scottish data zone
MSOA21 2021 MSOA names and codes EW|MSOA21CD,MSOA21NM|E02006682,Test MSOA
MSOA21 2022 IZ names and codes SC|IZ22CD,IZ22NM|S02000001,Test Scottish intermediate zone
SICBL Sub_ICB names and codes UK|SICBL26CD,SICBL26NM|E38000001,Test sub-ICB
RUC21 Rural Urban Indicator names and codes EW|RUC21IND,RUC21DESC,Urban_rural_flag|C1,Test EW rural classification,Rural
RUC21 Rural Urban Indicator names and codes SC|RUC21IND,RUC21DESC|1,Test Scottish rural classification
OAC21 names and codes UK|OAC21IND,Supergroup,Group,Subgroup|a1,Test OAC supergroup,Test OAC group,Test OAC subgroup
LEP_names and codes EN|LEP21CD,LEP21NM|E37000001,Test enterprise partnership
PFA Police Force Area names and codes UK|PFA23CD,PFA23NM|E23000026,Test police force
NSUL_LOOKUPS
printf 'TLK15,Test ITL3 area,E06000054,Test LAU1 area\n' >> Documents/ITL125_ITL225_ITL325_LAU125_LAD24_UK_LU.csv
zip -q -r nsul.zip nsul.csv Documents
mkdir NSUL
write_nsul_fixture 100000000001 E01034532 E02006682 NSUL/NSUL_TEST_EE.csv
write_nsul_fixture 100000000002 S01000001 S02000001 NSUL/NSUL_TEST_SC.csv S92000003 1
zip -q -r nsul-auto.zip NSUL Documents
printf 'RUC21IND,RUC21DESC\nC1,Conflicting rural label\n' > Documents/RUC21_CONFLICT.csv
zip -q -r nsul-conflicting.zip NSUL Documents
rm Documents/RUC21_CONFLICT.csv
for area in lsoa msoa; do
    if [[ "$area" == lsoa ]]; then code=E01034532; else code=E02006682; fi
    printf '{"type":"FeatureCollection","features":[{"type":"Feature","properties":{"%s21cd":"%s"},"geometry":{"type":"Polygon","coordinates":[[[-3,51],[-2,51],[-2,52],[-3,52],[-3,51]]]}}]}\n' \
        "$area" "$code" > "$area.geojson"
done
source_url=file://$workspace/source

# Purpose: Confirm that a command exits with an error.
# Arguments: Command and its arguments.
# Output: Prints an error and exits if the command unexpectedly succeeds.
expect_failure() {
    if "$@"; then
        printf 'Expected failure: %s\n' "$*" >&2
        exit 1
    fi
}

# Purpose: Check that lookup CSV and Parquet files exist and contain the same rows.
# Arguments: Dataset name and expected number of geography lookup files.
# Output: Exits on a missing file, wrong file count, or row mismatch.
assert_lookup_files() {
    local source=$1 expected=$2 parquet_file csv_file columns
    local -a lookup_files
    lookup_files=(data/lookups/"$source"/*.csv)
    [[ ${#lookup_files[@]} -eq "$expected" ]]
    lookup_files=(data/lookups/"$source"/*.parquet)
    [[ ${#lookup_files[@]} -eq "$expected" ]]
    for parquet_file in "${lookup_files[@]}"; do
        csv_file=${parquet_file%.parquet}.csv
        [[ -f "$csv_file" ]]
        columns='code, name'
        if [[ "$parquet_file" == */output_area_classification_21.parquet ]]; then
            columns='code, name, group_name, supergroup_name'
        fi
        LOOKUP_CSV="$csv_file" LOOKUP_PARQUET="$parquet_file" LOOKUP_COLUMNS="$columns" \
            duckdb -bail -noheader -list -f "$repository/tests/sql/compare-lookup-files.sql"
    done
}

cd "$workspace"
for script in download process; do
    bash "$script.sh" --help
    expect_failure bash "$script.sh" --dataset invalid
    expect_failure bash "$script.sh" --dataset
    expect_failure bash "$script.sh" --unknown
done
expect_failure bash download.sh --dataset nsul --nsul-url "$source_url/nsul.csv" --nsul-format invalid
expect_failure bash download.sh --dataset all --onspd-url "$source_url/postcodes.zip" --nsul-url "$source_url/missing.csv"
[[ ! -e data/downloads/onspd.zip && ! -e data/downloads/nsul.zip ]]

for dataset in onspd nsul all; do
    for geographies in false true; do
        rm -rf data
        options=(--dataset "$dataset" --onspd-url "$source_url/postcodes.zip"
            --nsul-url "$source_url/nsul-auto.zip" --lsoa-url "$source_url/lsoa.geojson"
            --msoa-url "$source_url/msoa.geojson")
        if "$geographies"; then options+=(--with-boundaries); fi
        bash download.sh "${options[@]}"
        mkdir -p data/source
        cp "$repository/data/source/nsul-geography-supplements.csv" data/source/
        if [[ "$dataset" != nsul ]]; then
            cmp source/postcodes.zip data/downloads/onspd.zip
        else
            [[ ! -e data/downloads/onspd.zip ]]
        fi
        if [[ "$dataset" != onspd ]]; then
            cmp source/nsul-auto.zip data/downloads/nsul.zip
        else
            [[ ! -e data/downloads/nsul.zip ]]
        fi
        [[ ! -e data/downloads/nsul.csv && ! -e data/prepared/nsul.parquet ]]
        if "$geographies"; then
            cmp source/lsoa.geojson data/downloads/lsoas.geojson
            cmp source/msoa.geojson data/downloads/msoas.geojson
        else
            [[ ! -e data/downloads/lsoas.geojson && ! -e data/downloads/msoas.geojson ]]
        fi
    done
done

expect_failure bash download.sh --dataset nsul --nsul-url "$source_url/nsul.csv"
expect_failure bash download.sh --dataset all --onspd-url "$source_url/nsul.zip" \
    --nsul-url "$source_url/missing.csv" --force
cmp source/nsul-auto.zip data/downloads/nsul.zip
cmp source/postcodes.zip data/downloads/onspd.zip
bash download.sh --dataset nsul --nsul-url "$source_url/nsul.zip" --force
cmp source/nsul.zip data/downloads/nsul.zip
bash process.sh --dataset nsul --nsul-member nsul.csv
duckdb -bail -noheader -list -c "SELECT CASE WHEN count(*) = 1 THEN true ELSE error('NSUL member extraction failed') END FROM read_parquet('data/prepared/nsul.parquet');"
bash download.sh --dataset nsul --nsul-url "$source_url/nsul-auto.zip" --nsul-format zip --force
bash process.sh --dataset nsul
duckdb -bail -noheader -list -c "SELECT CASE WHEN count(*) = 2 THEN true ELSE error('NSUL regional CSV merge failed') END FROM read_parquet('data/prepared/nsul.parquet');"
nsul_lookup_files=(data/lookups/nsul/*.parquet)
[[ ${#nsul_lookup_files[@]} -eq 20 && ! -e data/nsul-geography-lookups.parquet ]]
duckdb -bail -noheader -list -c "SELECT CASE WHEN count(*) = 1 THEN true ELSE error('NSUL lookup deduplication failed') END FROM read_parquet('data/lookups/nsul/international_territorial_level.parquet');"
cp -R data/lookups/nsul source/prepared-nsul-lookups
expect_failure bash process.sh --dataset nsul --nsul-file source/nsul-no-lookups.zip --nsul-member nsul.csv
diff -r source/prepared-nsul-lookups data/lookups/nsul
expect_failure bash process.sh --dataset nsul --nsul-file source/nsul-conflicting.zip
diff -r source/prepared-nsul-lookups data/lookups/nsul
expect_failure bash process.sh --dataset nsul --nsul-member missing.csv
duckdb -bail -noheader -list -c "SELECT CASE WHEN count(*) = 2 THEN true ELSE error('Failed ZIP processing changed NSUL Parquet') END FROM read_parquet('data/prepared/nsul.parquet');"
bash download.sh --dataset nsul --nsul-url "$source_url/nsul.csv" --nsul-format csv
cmp source/nsul.csv data/downloads/nsul.csv
bash download.sh --dataset nsul --nsul-url "$source_url/nsul.parquet" --nsul-format parquet --force
cmp source/nsul.parquet data/downloads/nsul.parquet
bash process.sh --dataset nsul --nsul-file data/downloads/nsul.csv
[[ -f data/prepared/nsul.parquet ]]
duckdb -bail -noheader -list -c "SELECT CASE WHEN count(*) = 1 THEN true ELSE error('NSUL CSV-to-Parquet conversion failed') END FROM read_parquet('data/prepared/nsul.parquet');"
bash process.sh --dataset nsul --nsul-file data/prepared/nsul.parquet
expect_failure bash process.sh --dataset nsul --nsul-file missing.csv
expect_failure bash process.sh --dataset nsul --nsul-file data/downloads/onspd.zip
rm data/downloads/lsoas.geojson
expect_failure bash process.sh --dataset nsul --with-boundaries
duckdb -bail -noheader -list -c "SELECT CASE WHEN count(*) = 1 THEN true ELSE error('Missing boundary changed NSUL output') END FROM read_parquet('data/prepared/nsul.parquet');"
[[ -z "$(find data -name 'download.*' -print)" ]]

mkdir -p data/onspd-parts
cp source/Data/multi_csv/ONSPD_AUG_2026_UK_AB.csv data/onspd-parts/stale.csv
bash process.sh --dataset all
assert_lookup_files onspd 9
assert_lookup_files nsul 20
duckdb -bail -noheader -list -c "SELECT CASE WHEN count(*) = 2 AND min(pcds) = 'BA15 1DS' THEN true ELSE error('Postcode conversion failed') END FROM read_parquet('data/prepared/onspd.parquet');"
cp data/prepared/onspd.parquet source/prepared-postcodes.parquet
expect_failure bash process.sh --dataset all --nsul-member missing.csv
cmp source/prepared-postcodes.parquet data/prepared/onspd.parquet
bash process.sh --dataset onspd --onspd-file source/postcodes-single.zip
duckdb -bail -noheader -list -c "SELECT CASE WHEN count(*) = 1 THEN true ELSE error('Single-file ONSPD conversion failed') END FROM read_parquet('data/prepared/onspd.parquet');"
[[ ! -e data/prepared/lsoas.parquet && ! -e data/prepared/msoas.parquet ]]
cp source/lsoa.geojson data/downloads/lsoas.geojson
bash process.sh --dataset nsul --with-boundaries
bash process.sh --dataset all --with-boundaries
[[ -z "$(find data -name 'process.*' -print)" ]]
bash createdb.sh --dataset all --with-boundaries
duckdb -bail -noheader -list ons-all-boundaries.duckdb \
    -f "$repository/tests/sql/verify-combined-boundary-build.sql"
printf 'All preparation tests passed.\n'

mv data/lookups data/full-lookups
bash process.sh --dataset all --config minimal-mappings.json
assert_lookup_files onspd 4
assert_lookup_files nsul 6
duckdb -bail -noheader -list -c "SELECT CASE WHEN count(*) = 10 THEN true ELSE error('Disabled NSUL columns were retained') END FROM (DESCRIBE 'data/prepared/nsul.parquet');"
bash createdb.sh --dataset all --config minimal-mappings.json --output minimal.duckdb
duckdb -bail -noheader -list minimal.duckdb -c "SELECT CASE WHEN count(*) = 8 THEN true ELSE error('Disabled lookup tables were retained') END FROM information_schema.tables WHERE table_type = 'BASE TABLE';"
printf 'Minimal preparation and build passed.\n'

python3 - <<'PY'
import json

with open('minimal-mappings.json') as mapping_file:
    config = json.load(mapping_file)
for geography, lookup in config['lookups'].items():
    lookup['enabled'] = geography == 'country'
config['lookups']['country']['table'] = 'nation'
config['lookups']['country']['nsul'][0][2] = 'CTRY25CD'
with open('renamed-mappings.json', 'w') as mapping_file:
    json.dump(config, mapping_file)
config['lookups']['country']['enabled'] = False
with open('no-lookups.json', 'w') as mapping_file:
    json.dump(config, mapping_file)
PY
bash process.sh --dataset nsul --config renamed-mappings.json
[[ -f data/lookups/nsul/nation.parquet && -f data/lookups/nsul/nation.csv ]]
bash createdb.sh --dataset nsul --config renamed-mappings.json --output renamed.duckdb
duckdb -bail -noheader -list renamed.duckdb -c "SELECT CASE WHEN count(*) = 1 THEN true ELSE error('Configured headers and names were ignored') END FROM vw_uprns WHERE nation_code = 'E92000001' AND nation_name = 'E92000001';"
bash process.sh --dataset nsul --config no-lookups.json --nsul-file source/nsul-no-lookups.zip --nsul-member nsul.csv
bash createdb.sh --dataset nsul --config no-lookups.json --nsul-lookups-dir missing --output no-lookups.duckdb
duckdb -bail -noheader -list no-lookups.duckdb -c "SELECT CASE WHEN count(*) = 1 THEN true ELSE error('Empty lookup selection was ignored') END FROM information_schema.tables WHERE table_type = 'BASE TABLE';"
printf 'Renamed and empty-lookup preparation passed.\n'