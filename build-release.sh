#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

if [[ $# -gt 1 ]]; then
	printf 'Usage: bash build-release.sh [output-directory]\n' >&2
	exit 1
fi
if [[ "${1:-}" == --help || "${1:-}" == -h ]]; then
	printf '%s\n' \
		'Usage: bash build-release.sh [output-directory]' \
		'Build and verify six ONS geography databases from prepared data.' \
		'The output directory must not already exist.'
	exit 0
fi

release_dir=${1:-dist/release-$(date +%Y%m%d-%H%M%S)}
if [[ -e "$release_dir" ]]; then
	printf 'Output directory already exists: %s\n' "$release_dir" >&2
	exit 1
fi
mkdir -p "$(dirname "$release_dir")"
release_parent=$(cd "$(dirname "$release_dir")" && pwd)
release_dir=$release_parent/$(basename "$release_dir")
mkdir "$release_dir"
mkdir "$release_dir/logs"

for dataset in onspd nsul all; do
	for with_boundaries in false true; do
		options=(--dataset "$dataset")
		filename="ons-$dataset"
		if "$with_boundaries"; then
			options+=(--with-boundaries)
			filename+=-boundaries
		fi
		filename+=.duckdb
		output=$release_dir/$filename
		bash createdb.sh "${options[@]}" --output "$output" 2>&1 | tee "$release_dir/logs/$filename.log"

		if [[ "$dataset" != nsul ]]; then
			duckdb -readonly -bail "$output" -c "LOAD spatial;
				SELECT CASE WHEN
					(SELECT count(*) FROM postcodes) = (SELECT count(*) FROM read_parquet('data/prepared/onspd.parquet'))
					AND (SELECT count(*) FROM vw_postcodes) = (SELECT count(*) FROM postcodes)
				THEN true ELSE error('Postcode import/view mismatch') END AS postcodes_verified;" \
				2>&1 | tee -a "$release_dir/logs/$filename.verify.log"
		fi
		if [[ "$dataset" != onspd ]]; then
			duckdb -readonly -bail "$output" -c "SELECT CASE WHEN
				(SELECT count(*) FROM uprns) = (SELECT count(*) FROM read_parquet('data/prepared/nsul.parquet'))
				AND (SELECT count(*) FROM vw_uprns) = (SELECT count(*) FROM uprns)
			THEN true ELSE error('UPRN import/view mismatch') END AS uprns_verified;" \
				2>&1 | tee -a "$release_dir/logs/$filename.verify.log"
		fi
		if "$with_boundaries"; then
			duckdb -readonly -bail "$output" -c "LOAD spatial;
				SELECT CASE WHEN
					(SELECT count(*) FROM lower_super_output_area) = (SELECT count(*) FROM read_parquet('data/prepared/lsoas.parquet'))
					AND (SELECT count(*) FROM middle_super_output_area) = (SELECT count(*) FROM read_parquet('data/prepared/msoas.parquet'))
				THEN true ELSE error('Boundary import mismatch') END AS boundaries_verified;" \
				2>&1 | tee -a "$release_dir/logs/$filename.verify.log"
		fi
done
done

(
	cd "$release_dir"
	shasum -a 256 ./*.duckdb > SHA256SUMS
	shasum -a 256 -c SHA256SUMS
)

printf 'Created and verified release databases in %s\n' "$release_dir"