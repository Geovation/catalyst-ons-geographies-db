-- Check source-to-view joins, Scottish names, and the maintained supplement.
LOAD spatial;

SELECT CASE WHEN count(*) = 1 THEN true ELSE error('Combined import failed') END
FROM vw_uprns n
JOIN lower_super_output_area l
    ON n.lower_super_output_area_21_code = l.code
JOIN middle_super_output_area m
    ON n.middle_super_output_area_21_code = m.code
JOIN postcodes p
    ON p.lower_super_output_area_21_code = l.code
WHERE ST_Contains(l.geometry, ST_Point(p.longitude, p.latitude));

SELECT CASE WHEN count(*) = 1 THEN true
    ELSE error('NSUL extra geography names failed') END
FROM vw_uprns
WHERE uprn = 100000000001
    AND health_area_name = 'Test health area'
    AND county_name = '(pseudo) England (UA/MD/LB)'
    AND travel_to_work_area_name = 'Test travel area'
    AND international_territorial_level_name = 'Test LAU1 area'
    AND lower_super_output_area_21_name = 'Test LSOA'
    AND middle_super_output_area_21_name = 'Test MSOA'
    AND rural_urban_21_name = 'Test EW rural classification'
    AND output_area_classification_21_name = 'Test OAC subgroup'
    AND output_area_classification_21_group_name = 'Test OAC group'
    AND output_area_classification_21_supergroup_name = 'Test OAC supergroup';

SELECT CASE WHEN count(*) = 1 THEN true
    ELSE error('Scottish NSUL geography names failed') END
FROM vw_uprns
WHERE uprn = 100000000002
    AND country_name = 'Scotland'
    AND lower_super_output_area_21_name = 'Test Scottish data zone'
    AND middle_super_output_area_21_name = 'Test Scottish intermediate zone'
    AND rural_urban_21_name = 'Test Scottish rural classification';

SELECT CASE WHEN count(*) = 1 THEN true
    ELSE error('Documented NSUL lookup supplement missing') END
FROM middle_super_output_area_21
WHERE code = 'E02000781' AND name = 'Redbridge 031';