# ONS geographies in DuckDB

Build local DuckDB databases from Office for National Statistics (ONS) postcode and address geography data. Use postcode and Unique Property Reference Number (UPRN) geography tables in applications or analysis.

## Getting started

You need DuckDB 1.5 or newer, Python 3, `curl`, and `unzip`. GDAL and GPQ are required only for boundary polygons. On macOS, install them with Homebrew:

```bash
brew install duckdb gdal
brew install planetlabs/tap/gpq
```

For other platforms, see the official installation guides for [DuckDB](https://duckdb.org/docs/installation/), [GDAL](https://gdal.org/download.html), and [GPQ](https://github.com/planetlabs/gpq).

## Build a database

The default build creates a postcode database. Download the data, prepare it, and build the DuckDB file:

```bash
bash download.sh
bash process.sh
bash createdb.sh
```

The output is `ons-onspd.duckdb`. To include UPRN data as well, use `--dataset all` in each step. The scripts download source data but do not publish or include a ready-made database.

Open the database with `duckdb ons-onspd.duckdb`. Postcode databases need DuckDB's Spatial extension for geometry queries:

```sql
LOAD spatial;
```

See [query examples](docs/queries.md) for postcode and UPRN lookups.

## Tests

Run the local test suites with:

```bash
bash tests/clean.sh
bash tests/preparation.sh
bash tests/build.sh
```

The tests use synthetic fixtures rather than downloading full ONS datasets. See [operations and testing](docs/operations.md) for dependencies and expected test diagnostics.

## Documentation

- [Interactive Data Selector (Web)](https://geovation.github.io/catalyst-ons-geographies-db/data-selector.html) — choose your datasets and geographies to generate custom configuration and build commands ([local file](docs/data-selector.html))
- [Data sources and coverage](docs/data-sources.md)
- [Operations: download, prepare, build, and clean](docs/operations.md)
- [Configure included geographies](docs/configuration.md)
- [Query examples](docs/queries.md)
- [Database sizes and releases](docs/releases.md)

## Built with

- [DuckDB](https://duckdb.org/) for data preparation and the output database
- Python standard library for mapping configuration and SQL generation
- [GDAL](https://gdal.org/) and [GPQ](https://github.com/planetlabs/gpq) for optional boundary preparation

## License and data terms

The project code is licensed under the [MIT License](LICENSE). ONS datasets have separate terms; check the terms for each source and release before redistributing data or database files. See [data sources and coverage](docs/data-sources.md).

## Contributing

Bug reports and pull requests are welcome through the [GitHub repository](https://github.com/Geovation/catalyst-ons-geographies).

## Maintainer

The project is maintained by [Geovation](https://github.com/Geovation).
