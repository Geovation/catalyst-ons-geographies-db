-- Confirm a lookup CSV and Parquet file contain the same rows and columns.
SELECT CASE WHEN count(*) = 0 THEN true
    ELSE error('CSV/Parquet lookup mismatch') END
FROM (
    (SELECT * FROM query(
        'SELECT ' || getenv('LOOKUP_COLUMNS') ||
        ' FROM read_csv(getenv(''LOOKUP_CSV''), header = true, delim = '','', all_varchar = true)'
    )
    EXCEPT ALL
    SELECT * FROM query(
        'SELECT ' || getenv('LOOKUP_COLUMNS') ||
        ' FROM read_parquet(getenv(''LOOKUP_PARQUET''))'
    ))
    UNION ALL
    (SELECT * FROM query(
        'SELECT ' || getenv('LOOKUP_COLUMNS') ||
        ' FROM read_parquet(getenv(''LOOKUP_PARQUET''))'
    )
    EXCEPT ALL
    SELECT * FROM query(
        'SELECT ' || getenv('LOOKUP_COLUMNS') ||
        ' FROM read_csv(getenv(''LOOKUP_CSV''), header = true, delim = '','', all_varchar = true)'
    ))
);