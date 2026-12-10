# Database sizes and releases

Scripts build local databases; they do not publish a GitHub release.

## Database sizes

On 22 October 2026, `benchmark.sh` compared 18 databases using DuckDB 1.5.6, ONSPD August 2026, NSUL September 2026, and 2021 England and Wales boundaries.

Database sizes in MiB:

| Selection | Data | Without boundaries | With boundaries |
| --- | --- | ---: | ---: |
| Core | ONSPD | 290.76 | 348.01 |
| Core | NSUL | 812.51 | 895.01 |
| Core | Both | 1,080.76 | 1,166.51 |
| Default | ONSPD | 316.01 | 372.01 |
| Default | NSUL | 1,050.01 | 1,141.76 |
| Default | Both | 1,342.01 | 1,431.26 |
| Full | ONSPD | 369.01 | 417.51 |
| Full | NSUL | 1,602.51 | 1,710.51 |
| Full | Both | 1,934.51 | 2,044.51 |

Default ONSPD is the smallest database with the default geographies (316.01 MiB). The full combined database with boundaries is largest (2,044.51 MiB), only 3.49 MiB below GitHub's 2 GiB asset limit. Defaults make the combined database 30% smaller than the full selection. Sizes vary between runs.

All 18 databases passed row-count checks. Boundary counts also matched. Benchmark results and logs are generated locally, not committed.

To repeat the comparison, use fully prepared fields, lookup names, and boundaries:

```bash
bash benchmark.sh dist/comparison-repeat
```

The destination must be new; the build needs about 18 GiB of free space. See [configuration](configuration.md) for the three selections.

## Build release databases

Download and prepare all datasets, including boundaries, using the [operations guide](operations.md). Then build and verify all six combinations:

```bash
bash build-release.sh
```

The script writes to a new timestamped folder under `dist/`. Pass a different path to choose the output folder. It does not download, prepare, or delete data. `bash clean.sh` removes generated data and `dist/` but preserves `data/source/`; stop active jobs before cleaning.

## Verify the databases

The script compares postcode, UPRN, and boundary row counts with the prepared files and verifies checksums. Review the logs and check that each asset is below GitHub's 2 GiB limit.

The 21 October 2026 rebuild contained 2,729,089 postcodes, 41,593,127 UPRNs, 35,672 LSOAs, and 7,264 MSOAs. Counts vary by release.

## Publish and verify

Check data terms before publishing. To verify checksums, replace `path/to/release` with the output directory:

```bash
shasum -a 256 -c path/to/release/SHA256SUMS
```

Upload assets with GitHub CLI:

```bash
gh release upload YOUR_RELEASE_TAG path/to/release/ons-*.duckdb path/to/release/SHA256SUMS
```

Check each asset against the 2 GiB limit. If compressed, checksum the compressed file; users must decompress it before opening it with DuckDB. See the [GitHub releases page](https://github.com/Geovation/catalyst-ons-geographies/releases).
