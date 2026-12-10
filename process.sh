#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
dataset=onspd
with_boundaries=false
onspd_file=data/downloads/onspd.zip
nsul_file=data/downloads/nsul.zip
nsul_member=
config=mappings.json

# Purpose: Show the supported preparation options.
# Arguments: None.
# Output: Writes help text to standard output.
usage() {
	printf '%s\n' \
		'Usage: bash process.sh [options]' \
		'  --dataset onspd|nsul|all  Dataset to prepare (default: onspd)' \
		'  --with-boundaries           Also prepare LSOA/MSOA boundaries' \
		'  --onspd-file PATH       ONSPD ZIP (default: data/downloads/onspd.zip)' \
		'  --nsul-file PATH            NSUL ZIP, CSV or Parquet (default: data/downloads/nsul.zip)' \
		'  --nsul-member PATH          Extract one CSV; otherwise combine regional NSUL CSVs' \
		'  --config PATH               Mapping configuration (default: mappings.json)' \
		'  --help                      Show this help'
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		--dataset|--onspd-file|--nsul-file|--nsul-member|--config)
			if [[ $# -lt 2 || -z "$2" || "$2" == --* ]]; then
				printf 'Missing value for %s\n' "$1" >&2
				exit 1
			fi
			case "$1" in
				--dataset) dataset=$2 ;;
				--onspd-file) onspd_file=$2 ;;
				--nsul-file) nsul_file=$2 ;;
				--nsul-member) nsul_member=$2 ;;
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
python3 mapping.py "$config" validate "$dataset"
if [[ "$dataset" != nsul && ! -f "$onspd_file" ]]; then
	printf 'ONSPD ZIP not found: %s (run download.sh first)\n' "$onspd_file" >&2
	exit 1
fi
if [[ "$dataset" != onspd ]]; then
	if [[ ! -f "$nsul_file" ]]; then
		printf 'NSUL input not found: %s\n' "$nsul_file" >&2
		exit 1
	fi
	case "$nsul_file" in
		*.zip|*.csv|*.CSV|*.parquet) ;;
		*) printf 'NSUL input must be ZIP, CSV or Parquet: %s\n' "$nsul_file" >&2; exit 1 ;;
	esac
fi
if "$with_boundaries"; then
	for boundary in data/downloads/lsoas.geojson data/downloads/msoas.geojson; do
		if [[ ! -f "$boundary" ]]; then
			printf 'Boundary input not found: %s (download with --with-boundaries)\n' "$boundary" >&2
			exit 1
		fi
	done
fi

mkdir -p data/prepared data/lookups
temporary_dir=$(mktemp -d data/process.XXXXXX)
trap 'rm -rf "$temporary_dir"' EXIT
mkdir "$temporary_dir/output"
export PROCESS_DIR="$temporary_dir"
for source in onspd nsul; do
	python3 mapping.py "$config" lookups "$source" > "$temporary_dir/$source-mappings"
	python3 mapping.py "$config" tables "$source" > "$temporary_dir/$source-tables"
done

# Purpose: Extract archive members matching a filename pattern as separate CSV files.
# Arguments: Archive path, member-name pattern, destination directory.
# Output: Creates numbered CSV files in the destination directory; exits if no member matches.
extract_csv_parts() {
	local archive=$1 pattern=$2 destination=$3
	local archive_member member_count=0
	mkdir "$destination"
	unzip -Z1 "$archive" > "$destination/members.txt"
	while IFS= read -r archive_member; do
		if [[ "$archive_member" == $pattern ]]; then
			member_count=$((member_count + 1))
			unzip -p "$archive" "$archive_member" > "$destination/part_$member_count.csv"
		fi
	done < "$destination/members.txt"
	if [[ "$member_count" -eq 0 ]]; then
		printf 'No CSV files matching %s in %s\n' "$pattern" "$archive" >&2
		exit 1
	fi
}

# Purpose: Save selected geography codes and names as CSV and Parquet files.
# Arguments: Lookup query, output path without an extension, optional output columns.
# Output: Writes one CSV file and one Parquet file beside the supplied output path.
export_lookup() {
	local source_query=$1 destination=$2 columns=${3:-code, name}
	LOOKUP_DESTINATION="$destination" duckdb -bail -c "
		CREATE TEMP TABLE prepared_lookup AS $source_query;
		COPY (SELECT $columns FROM prepared_lookup)
			TO (getenv('LOOKUP_DESTINATION') || '.csv') (HEADER);
		COPY (SELECT $columns FROM prepared_lookup)
			TO (getenv('LOOKUP_DESTINATION') || '.parquet');"
}

if [[ "$dataset" != nsul ]]; then
	printf 'Preparing ONSPD: %s\n' "$onspd_file"
	onspd_members=$(unzip -Z1 "$onspd_file")
	onspd_pattern='Data/ONSPD_*.csv'
	if [[ "$onspd_members" == *"Data/multi_csv/ONSPD_"* ]]; then
		onspd_pattern='Data/multi_csv/ONSPD_*.csv'
	fi
	extract_csv_parts "$onspd_file" "$onspd_pattern" "$temporary_dir/onspd"
	projection=$(python3 mapping.py "$config" projection onspd)
	duckdb -bail <<SQL
COPY (
	SELECT $projection
	FROM read_csv(getenv('PROCESS_DIR') || '/onspd/part_*.csv',
		header = true, all_varchar = true, union_by_name = true)
) TO (getenv('PROCESS_DIR') || '/output/onspd.parquet');
SQL
	mkdir "$temporary_dir/output/onspd-lookups"
	while IFS='|' read -r table member code name; do
		[[ -n "$table" ]] || continue
		extract_csv_parts "$onspd_file" "Documents/$member.csv" "$temporary_dir/lookup-$table"
		export_lookup "SELECT $code AS code, min($name) AS name
			FROM read_csv(getenv('PROCESS_DIR') || '/lookup-$table/part_*.csv', header = true, all_varchar = true, union_by_name = true)
			WHERE $code IS NOT NULL GROUP BY $code" "$temporary_dir/output/onspd-lookups/$table"
	done < "$temporary_dir/onspd-mappings"
fi

if [[ "$dataset" != onspd ]]; then
	printf 'Preparing NSUL: %s\n' "$nsul_file"
	case "$nsul_file" in
		*.zip)
			nsul_pattern=${nsul_member:-'*[Nn][Ss][Uu][Ll]_*.[Cc][Ss][Vv]'}
			extract_csv_parts "$nsul_file" "$nsul_pattern" "$temporary_dir/nsul"
			mkdir "$temporary_dir/nsul-lookups"
			printf 'geography,code,name\n' > "$temporary_dir/nsul-lookups/empty.csv"
			while IFS='|' read -r lookup geography member code name; do
				[[ -n "$lookup" ]] || continue
				extract_csv_parts "$nsul_file" "Documents/$member*.csv" "$temporary_dir/lookup-$lookup"
				LOOKUP_ID="$lookup" LOOKUP_GEOGRAPHY="$geography" duckdb -bail -c "COPY (
					SELECT DISTINCT getenv('LOOKUP_GEOGRAPHY') AS geography,
						upper(CAST($code AS VARCHAR)) AS code, CAST($name AS VARCHAR) AS name
					FROM read_csv(getenv('PROCESS_DIR') || '/lookup-' || getenv('LOOKUP_ID') || '/part_*.csv',
						header = true, all_varchar = true, union_by_name = true, null_padding = true)
					WHERE $code IS NOT NULL AND $name IS NOT NULL
				) TO (getenv('PROCESS_DIR') || '/nsul-lookups/' || getenv('LOOKUP_ID') || '.csv') (HEADER);"
			done < "$temporary_dir/nsul-mappings"
			duckdb -bail <<'SQL'
COPY (
	SELECT geography, code,
		CASE WHEN count(DISTINCT name) = 1 THEN min(name)
			ELSE error('Conflicting NSUL lookup names for ' || geography || ': ' || code)
		END AS name
	FROM (
		SELECT geography, code, name
		FROM read_csv(getenv('PROCESS_DIR') || '/nsul-lookups/*.csv', header = true, all_varchar = true)
		UNION ALL
		SELECT supplement.geography, supplement.code, supplement.name
		FROM read_csv('data/source/nsul-geography-supplements.csv', header = true, delim = ',', all_varchar = true) supplement
		WHERE NOT EXISTS (
			SELECT 1 FROM read_csv(getenv('PROCESS_DIR') || '/nsul-lookups/*.csv', header = true, all_varchar = true) supplied
			WHERE supplied.geography = supplement.geography AND supplied.code = supplement.code
		)
	)
	GROUP BY geography, code
) TO (getenv('PROCESS_DIR') || '/nsul-lookups/validated.parquet');
SQL
			mkdir "$temporary_dir/output/nsul-lookups"
			python3 mapping.py "$config" export nsul > "$temporary_dir/export.sql"
			duckdb -bail -f "$temporary_dir/export.sql"
			nsul_file="$temporary_dir/nsul/part_*.csv"
			;;
		*)
			while IFS='|' read -r table geography; do
				[[ -n "$table" ]] || continue
				if [[ ! -f "data/lookups/nsul/$table.parquet" ]]; then
					printf 'NSUL name lookup not found: data/lookups/nsul/%s.parquet (process the NSUL ZIP first)\n' "$table" >&2
					exit 1
				fi
			done < "$temporary_dir/nsul-tables"
			;;
	esac
	projection=$(python3 mapping.py "$config" projection nsul)
	case "$nsul_file" in
		*.parquet) nsul_reader="read_parquet(getenv('NSUL_SOURCE'))" ;;
		*) nsul_reader="read_csv(getenv('NSUL_SOURCE'), header = true, all_varchar = true, union_by_name = true, normalize_names = true)" ;;
	esac
	NSUL_SOURCE="$nsul_file" duckdb -bail <<SQL
COPY (
	SELECT $projection FROM $nsul_reader
) TO (getenv('PROCESS_DIR') || '/output/nsul.parquet');
SQL
fi

if "$with_boundaries"; then
	for area in lsoa msoa; do
		printf 'Preparing %s boundaries\n' "$area"
		ogr2ogr -f GeoJSON -select "${area}21cd" "$temporary_dir/$area.geojson" "data/downloads/${area}s.geojson"
		gpq convert "$temporary_dir/$area.geojson" "$temporary_dir/output/${area}s.parquet"
	done
fi

for prepared_file in "$temporary_dir/output/"*; do
	if [[ -d "$prepared_file" ]]; then
		lookup_source=${prepared_file##*/}
		destination=data/lookups/${lookup_source%-lookups}
		mkdir -p "$destination"
		for lookup_file in "$prepared_file/"*; do
			[[ -f "$lookup_file" ]] || continue
			mv "$lookup_file" "$destination/"
		done
	else
		mv "$prepared_file" data/prepared/
	fi
done
printf 'Prepared data for %s\n' "$dataset"