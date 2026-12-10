"""Validate geography mappings and generate SQL used by the build scripts.

The shared mappings.json file controls prepared columns, geography lookup
tables, and enriched views. This module turns that configuration into the
small SQL fragments consumed by process.sh and createdb.sh.
"""

import argparse
import json
import re
import sys


def quote_sql_identifier(value):
    """Quote an SQL identifier after validating its allowed characters.

    Args:
        value: Identifier supplied by the mapping configuration.

    Returns:
        The identifier enclosed in double quotes.

    Raises:
        ValueError: If the value is not a valid SQL identifier.
    """
    if not isinstance(value, str) or not re.fullmatch(r"[a-zA-Z_][a-zA-Z_0-9]*", value):
        raise ValueError(f"Invalid SQL identifier: {value!r}")
    return '"' + value + '"'


def quote_sql_string_literal(value):
    """Escape and quote a string value for use in SQL.

    Args:
        value: Text to include in an SQL statement.

    Returns:
        The value with SQL quotes escaped and surrounded by single quotes.
    """
    return "'" + value.replace("'", "''") + "'"


def get_enabled_dataset_fields(config, source):
    """Return source fields enabled directly and by their geography lookup.

    Args:
        config: The parsed geography mapping configuration.
        source: Dataset name, either ``onspd`` or ``nsul``.

    Returns:
        The enabled source-field mappings, provided one at a time.
    """
    for field in config["datasets"][source]["fields"]:
        lookup = config["lookups"].get(field.get("lookup"), {})
        if field.get("enabled", True) and lookup.get("enabled", True):
            yield field


def get_entity_column_name(config, field):
    """Find the database column name assigned to a source field.

    Args:
        config: The parsed geography mapping configuration.
        field: One source-field mapping from the configuration.

    Returns:
        The configured column name, or the lookup table's default code name.
    """
    return field.get("column") or config["lookups"][field["lookup"]]["table"] + "_code"


def get_lookup_extraction_instructions(config, source):
    """Return instructions for extracting the selected geography names.

    Args:
        config: The parsed geography mapping configuration.
        source: Dataset name, either ``onspd`` or ``nsul``.

    Returns:
        Pipe-separated instructions for ``process.sh``. Each instruction
        names the target table, source file pattern, and code/name columns;
        NSUL instructions also name the geography.
    """
    used = {field.get("lookup") for field in get_enabled_dataset_fields(config, source)}
    for geography, lookup in config["lookups"].items():
        if geography not in used:
            continue
        for lookup_index, (member, code, name) in enumerate(lookup.get(source, [])):
            if source == "onspd":
                yield "|".join((lookup["table"], member, quote_sql_identifier(code), quote_sql_identifier(name)))
                continue
            yield "|".join((f"{lookup['table']}-{lookup_index}", geography, member,
                            quote_sql_identifier(code), quote_sql_identifier(name)))
            for label, header in lookup.get("labels", {}).items():
                yield "|".join((f"{lookup['table']}-{lookup_index}-{label}", geography + "_" + label,
                                member, quote_sql_identifier(code), quote_sql_identifier(header)))


def get_enabled_lookup_tables(config, source):
    """Return lookup tables needed by the selected dataset.

    Args:
        config: The parsed geography mapping configuration.
        source: Dataset name, either ``onspd`` or ``nsul``.

    Returns:
        The needed database table names and mapping keys, one pair at a time.
    """
    used = {field.get("lookup") for field in get_enabled_dataset_fields(config, source)}
    for geography, lookup in config["lookups"].items():
        if geography in used and source in lookup:
            yield lookup["table"], geography


def build_prepared_column_selection_sql(config, source):
    """Build the SQL that selects and renames enabled source columns.

    Args:
        config: The parsed geography mapping configuration.
        source: Dataset name, either ``onspd`` or ``nsul``.

    Returns:
        A comma-separated SQL column list for the prepared data file.
    """
    return ", ".join(quote_sql_identifier(field["source"]) + " AS " +
                     quote_sql_identifier(field.get("prepared", field["source"]))
                     for field in get_enabled_dataset_fields(config, source))


def print_entity_table_and_view_sql(config, source):
    """Print SQL to create a postcode or UPRN table and its readable view.

    Args:
        config: The parsed geography mapping configuration.
        source: Dataset name, either ``onspd`` or ``nsul``.

    The SQL is written to standard output for the build script to run.
    """
    dataset = config["datasets"][source]
    table = quote_sql_identifier(dataset["table"])
    fields = list(get_enabled_dataset_fields(config, source))
    column_definitions, insert_expressions, view_columns, lookup_joins = [], [], [], []
    for field_index, field in enumerate(fields):
        column = get_entity_column_name(config, field)
        quoted_column = quote_sql_identifier(column)
        sql_type = field.get("type", "VARCHAR")
        column_definitions.append(f"{quoted_column} {sql_type}")
        value_expression = quote_sql_identifier(field.get("prepared", field["source"]))
        if field.get("transform") == "postcode":
            value_expression = f"replace({value_expression}, ' ', '')"
        elif field.get("transform") == "upper":
            value_expression = f"upper({value_expression})"
        insert_expressions.append(f"CAST({value_expression} AS {sql_type.removesuffix(' PRIMARY KEY')})")
        view_columns.append(f"entity.{quoted_column}")
        lookup = config["lookups"].get(field.get("lookup"), {})
        if source not in lookup:
            continue
        alias = f"lookup_{field_index}"
        key = quote_sql_identifier(lookup.get("key", "code"))
        lookup_joins.append(f"LEFT JOIN {quote_sql_identifier(lookup['table'])} {alias} ON entity.{quoted_column} = {alias}.{key}")
        view_name_column = field.get("name_column", re.sub(r"_(code|indicator)$", "", column) + "_name")
        view_columns.append(f"{alias}.name AS {quote_sql_identifier(view_name_column)}")
        for label in lookup.get("labels", {}):
            label_column = quote_sql_identifier(label)
            view_label_column = quote_sql_identifier(view_name_column.removesuffix("_name") + "_" + label)
            view_columns.append(f"{alias}.{label_column} AS {view_label_column}")
    if source == "onspd":
        column_definitions.append('geometry GEOMETRY')
        insert_expressions.append(f"ST_Point(CAST({quote_sql_identifier('long')} AS DOUBLE), CAST({quote_sql_identifier('lat')} AS DOUBLE))")
        view_columns.append("entity.geometry")
    print(f"CREATE TABLE {table} ({', '.join(column_definitions)});")
    print(f"INSERT INTO {table} SELECT {', '.join(insert_expressions)} FROM {source}_source;")
    if source == "onspd":
        print(f"CREATE INDEX postcodes_geom_idx ON {table} USING RTREE (geometry);")
    view_name = quote_sql_identifier("vw_" + dataset["table"])
    view_sql = (f"CREATE VIEW {view_name} AS SELECT {', '.join(view_columns)} "
                f"FROM {table} entity {' '.join(lookup_joins)};")
    print(view_sql)


def print_lookup_table_load_sql(config, source):
    """Print SQL to create and fill the selected geography name tables.

    Args:
        config: The parsed geography mapping configuration.
        source: Dataset name, either ``onspd`` or ``nsul``.

    The SQL is written to standard output for the build script to run.
    """
    for table, geography in get_enabled_lookup_tables(config, source):
        lookup = config["lookups"][geography]
        key = quote_sql_identifier(lookup.get("key", "code"))
        labels = list(lookup.get("labels", {}))
        columns = ["code", "name"] + labels
        print(f"CREATE TABLE IF NOT EXISTS {quote_sql_identifier(table)} ({key} VARCHAR PRIMARY KEY, name VARCHAR" +
              "".join(f", {quote_sql_identifier(label)} VARCHAR" for label in labels) + ");")
        print(f"INSERT INTO {quote_sql_identifier(table)} SELECT {', '.join(quote_sql_identifier(column) for column in columns)} "
              f"FROM read_parquet(getenv('{source.upper()}_LOOKUPS_DIR') || {quote_sql_string_literal('/' + table + '.parquet')}) "
              f"ON CONFLICT DO NOTHING;")


def print_nsul_lookup_export_sql(config, source):
    """Print SQL to save validated NSUL geography names as CSV and Parquet.

    Args:
        config: The parsed geography mapping configuration.
        source: Dataset name, normally ``nsul``.

    The SQL is written to standard output for the preparation script to run.
    """
    for table, geography in get_enabled_lookup_tables(config, source):
        lookup = config["lookups"][geography]
        selected_columns = ["base.code", "base.name"]
        label_joins = []
        for label_index, label in enumerate(lookup.get("labels", {})):
            alias = f"label_{label_index}"
            selected_columns.append(f"{alias}.name AS {quote_sql_identifier(label)}")
            label_joins.append(f"LEFT JOIN read_parquet(getenv('PROCESS_DIR') || '/nsul-lookups/validated.parquet') {alias} "
                               f"ON {alias}.geography = {quote_sql_string_literal(geography + '_' + label)} AND {alias}.code = base.code")
        query = (f"SELECT {', '.join(selected_columns)} FROM read_parquet(getenv('PROCESS_DIR') || '/nsul-lookups/validated.parquet') base "
                 f"{' '.join(label_joins)} WHERE base.geography = {quote_sql_string_literal(geography)}")
        for extension, options in (("csv", " (HEADER)"), ("parquet", "")):
            print(f"COPY ({query}) TO (getenv('PROCESS_DIR') || {quote_sql_string_literal('/output/nsul-lookups/' + table + '.' + extension)}){options};")


def validate_mapping_config(config):
    """Check mappings, identifiers, field types, and required fields.

    Args:
        config: The parsed geography mapping configuration.

    Raises:
        ValueError: If a mapping is invalid or conflicts with another mapping.
        KeyError: If a required mapping property is missing.
    """
    lookup_tables = set()
    reserved_tables = {"postcodes", "uprns", "lower_super_output_area", "middle_super_output_area"}
    for lookup in config["lookups"].values():
        quote_sql_identifier(lookup["table"])
        if lookup["table"] in lookup_tables or lookup["table"] in reserved_tables:
            raise ValueError(f"Duplicate or reserved lookup table: {lookup['table']}")
        lookup_tables.add(lookup["table"])
        if not isinstance(lookup["enabled"], bool):
            raise ValueError("Lookup enabled must be true or false")
    for source in ("onspd", "nsul"):
        column_names = set()
        for field in config["datasets"][source]["fields"]:
            quote_sql_identifier(field["source"])
            quote_sql_identifier(field.get("prepared", field["source"]))
            if "lookup" in field and field["lookup"] not in config["lookups"]:
                raise ValueError(f"Unknown lookup: {field['lookup']}")
            output_column = get_entity_column_name(config, field)
            quote_sql_identifier(output_column)
            if output_column in column_names:
                raise ValueError(f"Duplicate {source} column: {output_column}")
            column_names.add(output_column)
            if field.get("type", "VARCHAR") not in {"VARCHAR", "INTEGER", "DOUBLE", "UBIGINT PRIMARY KEY", "VARCHAR PRIMARY KEY"}:
                raise ValueError(f"Unsupported column type: {field['type']}")
            if not isinstance(field.get("enabled", True), bool):
                raise ValueError("Field enabled must be true or false")
            if field.get("transform") not in {None, "postcode", "upper"}:
                raise ValueError(f"Unsupported transform: {field['transform']}")
        enabled_fields = list(get_enabled_dataset_fields(config, source))
        if not any("PRIMARY KEY" in field.get("type", "") for field in enabled_fields):
            raise ValueError(f"{source} requires an enabled primary identifier")
        prepared_columns = {field.get("prepared", field["source"]) for field in enabled_fields}
        if source == "onspd" and not {"long", "lat"}.issubset(prepared_columns):
            raise ValueError("ONSPD geometry requires enabled long and lat fields")


def run_mapping_cli():
    """Read a mapping command, check its config, and print the requested output.

    The command-line interface is used by ``process.sh`` and ``createdb.sh``.
    """
    parser = argparse.ArgumentParser(
        description="Check geography mappings or create SQL and field lists for the data pipeline."
    )
    parser.add_argument("config")
    parser.add_argument("action", choices=["lookups", "tables", "projection", "prepared", "build", "load", "export", "validate"])
    parser.add_argument("source", choices=["onspd", "nsul", "all"])
    args = parser.parse_args()
    with open(args.config) as mapping_file:
        config = json.load(mapping_file)
    validate_mapping_config(config)
    if args.action == "validate":
        return
    if args.action == "lookups":
        print("\n".join(get_lookup_extraction_instructions(config, args.source)))
    elif args.action == "tables":
        table_rows = ("|".join(row) for row in get_enabled_lookup_tables(config, args.source))
        print("\n".join(table_rows))
    elif args.action == "projection":
        print(build_prepared_column_selection_sql(config, args.source))
    elif args.action == "prepared":
        prepared_columns = (
            quote_sql_identifier(field.get("prepared", field["source"]))
            for field in get_enabled_dataset_fields(config, args.source)
        )
        print(", ".join(prepared_columns))
    elif args.action == "build":
        print_entity_table_and_view_sql(config, args.source)
    elif args.action == "load":
        print_lookup_table_load_sql(config, args.source)
    elif args.action == "export":
        print_nsul_lookup_export_sql(config, args.source)


if __name__ == "__main__":
    try:
        run_mapping_cli()
    except (ValueError, KeyError, OSError) as error:
        sys.exit(f"Mapping configuration error: {error}")