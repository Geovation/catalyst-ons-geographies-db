-- Create the synthetic postcode, UPRN, geography, and boundary inputs.
LOAD spatial;

COPY (WITH postcode_fixture AS (
    SELECT 'BA15 1DS' AS pcds, NULL::VARCHAR AS doterm,
        'E99999999' AS cty25cd, 'E99999999' AS ced25cd,
        'E06000054' AS lad25cd, 'E05013407' AS wd25cd,
        382678 AS east1m, 160818 AS north1m, 'E92000001' AS ctry25cd,
        'E12000009' AS rgn25cd, 'E14001356' AS pcon24cd,
        'E00163467' AS oa11cd, 'E01032050' AS lsoa11cd,
        'E02006682' AS msoa11cd, 'E63012462' AS bua24cd,
        'D1' AS ruc11ind, 27325 AS imd20ind, 'E00163467' AS oa21cd,
        'E01034532' AS lsoa21cd, 'E02006682' AS msoa21cd,
        51.346176 AS lat, -2.250094 AS long
)
SELECT pcds, doterm, cty25cd, ced25cd, lad25cd, wd25cd, east1m, north1m,
    ctry25cd, rgn25cd, pcon24cd, oa11cd, lsoa11cd, msoa11cd, bua24cd,
    ruc11ind, imd20ind, oa21cd, lsoa21cd, msoa21cd, lat, long
FROM postcode_fixture
UNION ALL
SELECT 'BA15 2DS', doterm, 'ZZ-COUNTY', 'ZZ-CED', 'ZZ-LAD', 'ZZ-WARD',
    east1m, north1m, 'ZZ-COUNTRY', 'ZZ-REGION', 'ZZ-PCON', oa11cd,
    lsoa11cd, msoa11cd, 'ZZ-BUA', 'ZZ-RUC', imd20ind, oa21cd,
    lsoa21cd, msoa21cd, lat, long
FROM postcode_fixture)
TO 'data/prepared/onspd.parquet';

COPY (SELECT 'E63012462' AS code, 'Bradford-on-Avon' AS name) TO 'data/lookups/onspd/built_up_area.parquet';
COPY (SELECT 'E92000001' AS code, 'England' AS name) TO 'data/lookups/onspd/country.parquet';
COPY (SELECT 'E99999999' AS code, 'England (UA/MD/LB)' AS name) TO 'data/lookups/onspd/county.parquet';
COPY (SELECT 'E99999999' AS code, 'Not applicable' AS name) TO 'data/lookups/onspd/county_electoral_division.parquet';
COPY (SELECT 'E06000054' AS code, 'Wiltshire' AS name) TO 'data/lookups/onspd/local_authority_district.parquet';
COPY (SELECT 'E12000009' AS code, 'South West' AS name) TO 'data/lookups/onspd/region.parquet';
COPY (SELECT 'D1' AS code, 'Rural town and fringe' AS name) TO 'data/lookups/onspd/rural_urban_11_indicator.parquet';
COPY (SELECT 'E14001356' AS code, 'Melksham and Devizes' AS name) TO 'data/lookups/onspd/westminster_parliamentary_constituency.parquet';
COPY (SELECT 'E05013407' AS code, 'Bradford-on-Avon South' AS name) TO 'data/lookups/onspd/ward.parquet';
COPY (SELECT 'E01034532' AS lsoa21cd, ST_GeomFromText('POLYGON ((-3 51, -2 51, -2 52, -3 52, -3 51))') AS geometry) TO 'data/prepared/lsoas.parquet';
COPY (SELECT 'E02006682' AS msoa21cd, ST_GeomFromText('POLYGON ((-3 51, -2 51, -2 52, -3 52, -3 51))') AS geometry) TO 'data/prepared/msoas.parquet';

COPY (SELECT '100000000001' AS UPRN, 492209.5 AS GRIDGB1E, 240804.25 AS GRIDGB1N,
    'BA15 1DS' AS PCDS, 'E00163467' AS OA21CD, 'E99999999' AS CTY26CD,
    'E99999999' AS CED25CD, 'E06000054' AS LAD26CD, 'E05013407' AS WD26CD,
    'E38000001' AS HLTH19CD, 'E92000001' AS CTRY26CD, 'E12000009' AS RGN26CD,
    'E14001356' AS PCON24CD, 'E30000001' AS EER20CD, 'E30000001' AS TTWA15CD,
    'E06000054' AS ITL25CD, NULL::VARCHAR AS NPARK16CD, 'E01034532' AS LSOA21CD,
    'E02006682' AS MSOA21CD, NULL::VARCHAR AS WZ11CD, 'E38000001' AS SICBL26CD,
    'E63012462' AS BUA24CD, 'E34000001' AS BUASD11CD, 'C1' AS RUC21IND,
    'A1' AS OAC21IND, NULL::VARCHAR AS LEP21CD1, NULL::VARCHAR AS LEP21CD2,
    'E23000026' AS PFA23CD, 28788 AS IMD25IND) TO 'data/downloads/nsul.csv' (HEADER);
COPY (SELECT uprn, gridgb1e, gridgb1n, pcds, oa21cd, cty26cd, ced25cd,
    lad26cd, wd26cd, hlth19cd, ctry26cd, rgn26cd, pcon24cd, eer20cd,
    ttwa15cd, itl25cd, npark16cd, lsoa21cd, msoa21cd, wz11cd, sicbl26cd,
    bua24cd, buasd11cd, ruc21ind, oac21ind, lep21cd1, lep21cd2, pfa23cd,
    imd25ind FROM read_csv('data/downloads/nsul.csv', all_varchar = true))
TO 'data/prepared/nsul.parquet';

CREATE TEMP VIEW nsul_lookup_fixture AS
SELECT geography, code, name FROM (VALUES
    ('country', 'E92000001', 'England (NSUL)'),
    ('country', 'W92000004', 'Wales'),
    ('health_area', 'E38000001', 'Test health area'),
    ('european_electoral_region', 'E30000001', 'Test electoral region'),
    ('travel_to_work_area', 'E30000001', 'Test travel area'),
    ('international_territorial_level', 'E06000054', 'Test ITL area'),
    ('lower_super_output_area_21', 'E01034532', 'Test LSOA'),
    ('middle_super_output_area_21', 'E02006682', 'Test MSOA'),
    ('sub_integrated_care_board', 'E38000001', 'Test sub-ICB'),
    ('rural_urban_21', 'C1', 'Test rural classification'),
    ('output_area_classification_21', 'A1', 'Test OAC subgroup'),
    ('output_area_classification_21_group', 'A1', 'Test OAC group'),
    ('output_area_classification_21_supergroup', 'A1', 'Test OAC supergroup'),
    ('police_force_area', 'E23000026', 'Test police force')
) AS lookup(geography, code, name);

COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'built_up_area_24') TO 'data/lookups/nsul/built_up_area.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'country') TO 'data/lookups/nsul/country.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'county') TO 'data/lookups/nsul/county.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'county_electoral_division') TO 'data/lookups/nsul/county_electoral_division.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'local_authority_district') TO 'data/lookups/nsul/local_authority_district.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'region') TO 'data/lookups/nsul/region.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'ward') TO 'data/lookups/nsul/ward.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'westminster_parliamentary_constituency') TO 'data/lookups/nsul/westminster_parliamentary_constituency.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'health_area') TO 'data/lookups/nsul/health_area.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'european_electoral_region') TO 'data/lookups/nsul/european_electoral_region.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'travel_to_work_area') TO 'data/lookups/nsul/travel_to_work_area.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'international_territorial_level') TO 'data/lookups/nsul/international_territorial_level.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'national_park') TO 'data/lookups/nsul/national_park.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'lower_super_output_area_21') TO 'data/lookups/nsul/lower_super_output_area_21.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'middle_super_output_area_21') TO 'data/lookups/nsul/middle_super_output_area_21.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'sub_integrated_care_board') TO 'data/lookups/nsul/sub_integrated_care_board.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'rural_urban_21') TO 'data/lookups/nsul/rural_urban_21_indicator.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'local_enterprise_partnership') TO 'data/lookups/nsul/local_enterprise_partnership.parquet';
COPY (SELECT code, name FROM nsul_lookup_fixture WHERE geography = 'police_force_area') TO 'data/lookups/nsul/police_force_area.parquet';
COPY (SELECT subgroup.code, subgroup.name, parent_group.name AS group_name,
    supergroup.name AS supergroup_name
    FROM nsul_lookup_fixture subgroup
    LEFT JOIN nsul_lookup_fixture parent_group
        ON parent_group.geography = 'output_area_classification_21_group'
        AND parent_group.code = subgroup.code
    LEFT JOIN nsul_lookup_fixture supergroup
        ON supergroup.geography = 'output_area_classification_21_supergroup'
        AND supergroup.code = subgroup.code
    WHERE subgroup.geography = 'output_area_classification_21')
TO 'data/lookups/nsul/output_area_classification_21.parquet';

-- Export CSV cases used to test invalid and duplicate UPRN handling.
COPY (SELECT pcds, doterm, cty25cd, ced25cd, lad25cd, wd25cd, east1m,
    north1m, ctry25cd, rgn25cd, pcon24cd, oa11cd, lsoa11cd, msoa11cd,
    bua24cd, ruc11ind, imd20ind, oa21cd, lsoa21cd, msoa21cd, lat, long
    FROM read_parquet('data/prepared/onspd.parquet'))
TO 'data/custom-postcodes.csv' (HEADER);

COPY (SELECT 'bad-uprn' AS uprn, gridgb1e, gridgb1n, pcds, oa21cd, cty26cd,
    ced25cd, lad26cd, wd26cd, hlth19cd, ctry26cd, rgn26cd, pcon24cd,
    eer20cd, ttwa15cd, itl25cd, npark16cd, lsoa21cd, msoa21cd, wz11cd,
    sicbl26cd, bua24cd, buasd11cd, ruc21ind, oac21ind, lep21cd1, lep21cd2,
    pfa23cd, imd25ind
    FROM read_csv('data/downloads/nsul.csv', all_varchar = true) LIMIT 1)
TO 'data/invalid.csv' (HEADER);

COPY (WITH one_row AS (
    SELECT * FROM read_csv('data/downloads/nsul.csv', all_varchar = true) LIMIT 1
)
SELECT * FROM one_row UNION ALL SELECT * FROM one_row)
TO 'data/duplicate.csv' (HEADER);