# Operations

The pipeline has three steps: download source files, prepare selected fields and names, then build a DuckDB database. Each step can be run on its own.

## Requirements

- DuckDB command-line tool, version 1.5 or newer
- Python 3 (standard library only)
- `curl` and `unzip` for downloads and archives
- `zip` for the preparation test fixtures
- GDAL and GPQ only when preparing map boundaries

The README gives Homebrew commands for macOS. Install these tools from their official sources on other platforms.

## Download

```bash
bash download.sh --dataset onspd
bash download.sh --dataset nsul
bash download.sh --dataset all --with-boundaries
```

The default is ONSPD without boundaries. Files are saved under `data/downloads/`. Downloads are staged until all requested transfers succeed. Existing files are not replaced unless `--force` is provided. `--force` only replaces downloaded files; it does not prepare them.

Use `--onspd-url`, `--nsul-url`, `--lsoa-url`, and `--msoa-url` to select other source URLs. `--nsul-format csv|parquet|zip` selects the NSUL download format. The scripts use stable ONS download links by default. See the [ONS Open Geography Portal](https://geoportal.statistics.gov.uk/) for other releases.

## Prepare

```bash
bash process.sh --dataset onspd
bash process.sh --dataset nsul
bash process.sh --dataset all --with-boundaries
```

The preparation step selects fields and saves them in Parquet files, a compact format for tabular data. ONSPD ZIP files are prepared as `data/prepared/onspd.parquet`. NSUL ZIP, CSV, or Parquet inputs are prepared as `data/prepared/nsul.parquet`; ZIP inputs combine regional CSV files by default. Use `--onspd-file` or `--nsul-file` to select another input. Use `--nsul-member` when a ZIP contains a single CSV with a nonstandard name.

Each enabled geography name lookup is saved as a CSV and Parquet pair under `data/lookups/onspd/` or `data/lookups/nsul/`. Database builds read the Parquet files. Boundary preparation converts downloaded GeoJSON map files to `data/prepared/lsoas.parquet` and `data/prepared/msoas.parquet`; it requires GDAL and GPQ.

Preparation uses a temporary work folder and publishes files only after conversion succeeds. Missing source files, selected name lists, or conflicting NSUL names stop the process without replacing existing prepared files. If using a standalone NSUL CSV or Parquet input, prepare the release ZIP first so the name lookups are available.

## Build

```bash
bash createdb.sh
bash createdb.sh --dataset nsul
bash createdb.sh --dataset all --with-boundaries
```

The default output is `ons-onspd.duckdb`. Choose `onspd`, `nsul`, or `all`; each choice can include boundaries with `--with-boundaries`. Use `--output PATH` to choose another output file. Existing databases are never overwritten. Builds use a temporary file and publish the finished database only after imports succeed.

ONSPD inputs can be CSV or Parquet; NSUL inputs can be CSV or Parquet. Use `--onspd-file`, `--nsul-file`, `--onspd-lookups-dir`, and `--nsul-lookups-dir` to select prepared files. A build checks for all required name lists before starting. See [configuration](configuration.md) to choose which geographies to include.

All scripts resolve relative paths from the repository folder, even when called from elsewhere. Run a script with `--help` to see its complete options.

## Data layout

```text
data/
  downloads/       Downloaded source files and boundary maps
  prepared/        Selected ONSPD/NSUL fields and boundary Parquet files
  lookups/
    onspd/         ONSPD geography names in CSV and Parquet
    nsul/          NSUL geography names in CSV and Parquet
  source/          Maintained NSUL geography supplements
```

Large prepared postcode and UPRN files are generated locally and are not intended for Git. Lookup and boundary files may be eligible for Git. Check file sizes and staged changes before committing generated files.

## Remove generated data

`bash clean.sh` removes generated content under `data/` except `data/source/`, and removes `dist/`. It also removes release logs and checksum files. Root-level databases and files elsewhere are left untouched. Tracked generated files appear as deletions in Git. Stop downloads, preparation, and database sessions before cleaning.

## Tests

```bash
bash tests/clean.sh
bash tests/preparation.sh
bash tests/build.sh
```

The tests use local sample data and do not download full ONS datasets. Preparation tests need `curl`, `zip`, `unzip`, GDAL, GPQ, and DuckDB with its Spatial extension. Build tests cover all dataset and boundary combinations, lookup and spatial queries, CSV and Parquet inputs, and failure handling.

Some tests deliberately print errors while checking that invalid options, missing inputs, invalid or duplicate UPRNs, conflicting names, and existing outputs fail safely. A successful suite exits with status zero and ends with `All preparation tests passed.` or `All build profile tests passed.`
