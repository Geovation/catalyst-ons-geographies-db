#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
output_dir=${1:-dist/comparison}
if [[ -e "$output_dir" ]]; then
	printf 'Comparison directory already exists: %s\n' "$output_dir" >&2
	exit 1
fi
mkdir -p "$output_dir/configs" "$output_dir/logs"
python3 - "$output_dir" <<'PY'
import copy
import json
import pathlib
import sys

destination = pathlib.Path(sys.argv[1])
with open('mappings.json') as mapping_file:
    defaults = json.load(mapping_file)
for profile in ('core', 'default', 'full'):
    config = copy.deepcopy(defaults)
    if profile != 'default':
        for lookup in config['lookups'].values():
            lookup['enabled'] = profile == 'full'
        for dataset in config['datasets'].values():
            for field in dataset['fields']:
                if profile == 'full':
                    field['enabled'] = True
                elif 'enabled' in field:
                    field['enabled'] = False
    with (destination / 'configs' / f'{profile}.json').open('w') as mapping_file:
        json.dump(config, mapping_file, indent=2)
PY

postcode_rows=$(duckdb -bail -noheader -list -c "SELECT count(*) FROM read_parquet('data/prepared/onspd.parquet');")
uprn_rows=$(duckdb -bail -noheader -list -c "SELECT count(*) FROM read_parquet('data/prepared/nsul.parquet');")
printf 'profile,dataset,boundaries,bytes,seconds,file\n' > "$output_dir/results.csv"
for profile in core default full; do
	config=$output_dir/configs/$profile.json
	for dataset in onspd nsul all; do
		for boundaries in false true; do
			filename=ons-$dataset-$profile
			options=(--dataset "$dataset" --config "$config")
			if "$boundaries"; then
				filename+=-boundaries
				options+=(--with-boundaries)
			fi
			output=$output_dir/$filename.duckdb
			printf 'Building %s\n' "$output"
			started=$(date +%s)
			bash createdb.sh "${options[@]}" --output "$output" > "$output_dir/logs/$filename.log" 2>&1
			elapsed=$(($(date +%s) - started))
			checks=()
			if [[ "$dataset" != nsul ]]; then
				checks+=(-c "SELECT CASE WHEN (SELECT count(*) FROM postcodes) = $postcode_rows
					AND (SELECT count(*) FROM vw_postcodes) = $postcode_rows
					AND (SELECT count(*) FROM duckdb_indexes() WHERE index_name = 'postcodes_geom_idx') = 1
					THEN true ELSE error('Postcode verification failed') END;")
			fi
			if [[ "$dataset" != onspd ]]; then
				checks+=(-c "SELECT CASE WHEN (SELECT count(*) FROM uprns) = $uprn_rows
					AND (SELECT count(*) FROM vw_uprns) = $uprn_rows
					THEN true ELSE error('UPRN verification failed') END;")
			fi
			if "$boundaries"; then
				checks+=(-c "SELECT CASE WHEN
					(SELECT count(*) FROM lower_super_output_area) = (SELECT count(*) FROM read_parquet('data/prepared/lsoas.parquet'))
					AND (SELECT count(*) FROM middle_super_output_area) = (SELECT count(*) FROM read_parquet('data/prepared/msoas.parquet'))
					AND (SELECT count(*) FROM duckdb_indexes() WHERE index_name IN ('lsoa_geom_idx', 'msoa_geom_idx')) = 2
					THEN true ELSE error('Boundary verification failed') END;")
			fi
			duckdb -readonly -bail -noheader -list "$output" -c 'LOAD spatial;' "${checks[@]}" > "$output_dir/logs/$filename.verify.log" 2>&1
			bytes=$(wc -c < "$output" | tr -d ' ')
			printf '%s,%s,%s,%s,%s,%s\n' "$profile" "$dataset" "$boundaries" "$bytes" "$elapsed" "$output" >> "$output_dir/results.csv"
			printf 'Verified %s: %s bytes (%ss build)\n' "$filename" "$bytes" "$elapsed"
		done
	done
done
printf 'Comparison complete: %s/results.csv\n' "$output_dir"