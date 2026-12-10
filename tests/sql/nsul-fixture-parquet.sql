-- Convert the NSUL fixture CSV into the input shape used by process tests.
COPY (SELECT uprn, gridgb1e, gridgb1n, pcds, oa21cd, cty26cd, ced25cd,
    lad26cd, wd26cd, hlth19cd, ctry26cd, rgn26cd, pcon24cd, eer20cd,
    ttwa15cd, itl25cd, npark16cd, lsoa21cd, msoa21cd, wz11cd, sicbl26cd,
    bua24cd, buasd11cd, ruc21ind, oac21ind, lep21cd1, lep21cd2,
    pfa23cd, imd25ind
    FROM read_csv('nsul.csv', all_varchar = true))
TO 'nsul.parquet';