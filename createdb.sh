#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
dataset=onspd
with_boundaries=false
onspd_file=data/prepared/onspd.parquet
nsul_file=data/prepared/nsul.parquet
onspd_lookups_dir=data/lookups/onspd
nsul_lookups_dir=data/lookups/nsul
output=
config=mappings.json

# Purpose: Show the supported database build options.
# Arguments: None.
# Output: Writes help text to standard output.
usage() {
	printf '%s\n' \
		'Usage: bash createdb.sh [options]' \
		'  --dataset onspd|nsul|all  Dataset to include (default: onspd)' \
		'  --with-boundaries           Include LSOA and MSOA boundaries' \
		'  --onspd-file PATH       ONSPD CSV or Parquet input (default: data/prepared/onspd.parquet)' \
		'  --nsul-file PATH            NSUL CSV or Parquet (default: data/prepared/nsul.parquet)' \
		'  --onspd-lookups-dir PATH    ONSPD geography CSV/Parquet folder (default: data/lookups/onspd)' \
		'  --nsul-lookups-dir PATH     NSUL geography CSV/Parquet folder (default: data/lookups/nsul)' \
		'  --output PATH               Override ons-<dataset>[-boundaries].duckdb' \
		'  --config PATH               Mapping configuration (default: mappings.json)' \
		'  --help                      Show this help'
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		--dataset|--onspd-file|--nsul-file|--onspd-lookups-dir|--nsul-lookups-dir|--output|--config)
			if [[ $# -lt 2 || -z "$2" || "$2" == --* ]]; then
				printf 'Missing value for %s\n' "$1" >&2
				exit 1
			fi
			case "$1" in
				--dataset) dataset=$2 ;;
				--onspd-file) onspd_file=$2 ;;
				--nsul-file) nsul_file=$2 ;;
				--onspd-lookups-dir) onspd_lookups_dir=$2 ;;
				--nsul-lookups-dir) nsul_lookups_dir=$2 ;;
				--output) output=$2 ;;
				--config) config=$2 ;;
			esac
			shift 2
			;;
		--with-boundaries) with_boundaries=true; shift ;;
		--help|-h) usage; exit 0 ;;
		*) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; exit 1 ;;
	esac
done

case "$dataset" in
	onspd|nsul|all) ;;
	*) printf 'Invalid dataset: %s\n' "$dataset" >&2; exit 1 ;;
esac

if [[ -z "$output" ]]; then
	output=ons-$dataset
	if "$with_boundaries"; then output+=-boundaries; fi
	output+=.duckdb
fi

python3 mapping.py "$config" validate "$dataset"
for source in onspd nsul; do
	if [[ "$dataset" != all && "$dataset" != "$source" ]]; then continue; fi
	if [[ "$source" == onspd ]]; then
		lookup_dir=$onspd_lookups_dir
	else
		lookup_dir=$nsul_lookups_dir
	fi
	lookup_tables=$(python3 mapping.py "$config" tables "$source")
	while IFS='|' read -r table geography; do
		[[ -n "$table" ]] || continue
		if [[ ! -f "$lookup_dir/$table.parquet" ]]; then
			printf '%s name lookup not found: %s/%s.parquet (run process.sh first)\n' "$source" "$lookup_dir" "$table" >&2
			exit 1
		fi
	done <<< "$lookup_tables"
done

if [[ -e "$output" ]]; then
	printf 'Output already exists: %s (choose another --output or remove it first)\n' "$output" >&2
	exit 1
fi
if [[ "$dataset" != onspd && ! -f "$nsul_file" ]]; then
	printf 'NSUL input not found: %s\n' "$nsul_file" >&2
	exit 1
fi
if [[ "$dataset" != nsul && ! -f "$onspd_file" ]]; then
	printf 'ONSPD input not found: %s\n' "$onspd_file" >&2
	exit 1
fi
if [[ "$dataset" != nsul ]]; then
	case "$onspd_file" in
		*.csv|*.CSV) onspd_reader="read_csv(getenv('ONSPD_FILE'), header = true, all_varchar = true, normalize_names = true)" ;;
		*.parquet) onspd_reader="read_parquet(getenv('ONSPD_FILE'))" ;;
		*) printf 'ONSPD input must be CSV or Parquet: %s\n' "$onspd_file" >&2; exit 1 ;;
	esac
fi
if [[ "$dataset" != onspd ]]; then
	case "$nsul_file" in
		*.csv|*.CSV) nsul_reader="read_csv(getenv('NSUL_FILE'), header = true, all_varchar = true, normalize_names = true)" ;;
		*.parquet) nsul_reader="read_parquet(getenv('NSUL_FILE'))" ;;
		*) printf 'NSUL input must be CSV or Parquet: %s\n' "$nsul_file" >&2; exit 1 ;;
	esac
fi
if "$with_boundaries"; then
	for boundary in data/prepared/lsoas.parquet data/prepared/msoas.parquet; do
		if [[ ! -f "$boundary" ]]; then
			printf 'Boundary input not found: %s (run download.sh and process.sh)\n' "$boundary" >&2
			exit 1
		fi
	done
fi

temporary_dir=$(mktemp -d "${output}.build.XXXXXX")
trap 'rm -rf "$temporary_dir"' EXIT
database=$temporary_dir/database.duckdb
sql_database=${database//\'/\'\'}
commands=(-c "ATTACH '$sql_database' AS build (STORAGE_VERSION 'v1.5.0'); USE build;")
if [[ "$dataset" != nsul ]] || "$with_boundaries"; then
	commands+=(-c 'INSTALL spatial; LOAD spatial;')
fi
for source in onspd nsul; do
	if [[ "$dataset" != all && "$dataset" != "$source" ]]; then continue; fi
	python3 mapping.py "$config" load "$source" > "$temporary_dir/$source-lookups.sql"
	python3 mapping.py "$config" build "$source" > "$temporary_dir/$source.sql"
	if [[ "$source" == onspd ]]; then reader=$onspd_reader; else reader=$nsul_reader; fi
	columns=$(python3 mapping.py "$config" prepared "$source")
	commands+=(-c ".read $temporary_dir/$source-lookups.sql"
		-c "CREATE TEMP VIEW ${source}_source AS SELECT $columns FROM $reader;"
		-c ".read $temporary_dir/$source.sql")
done
if "$with_boundaries"; then
	commands+=(-c '.read schema/tbl_lower_super_output_area.sql'
		-c '.read schema/tbl_middle_super_output_area.sql'
		-c '.read load_boundaries.sql'
		-c '.read schema/tbl_lower_super_output_area_indexes.sql'
		-c '.read schema/tbl_middle_super_output_area_indexes.sql')
fi
NSUL_FILE="$nsul_file" NSUL_LOOKUPS_DIR="$nsul_lookups_dir" ONSPD_FILE="$onspd_file" ONSPD_LOOKUPS_DIR="$onspd_lookups_dir" duckdb -bail "${commands[@]}"

mv "$database" "$output"
printf 'Created %s\n' "$output"