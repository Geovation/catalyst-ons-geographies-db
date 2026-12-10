# Choose included geographies

[`mappings.json`](../mappings.json) is the shared configuration for `process.sh` and `createdb.sh`. It controls which source fields are prepared, which geography names are loaded, and which columns appear in the database.

Use the [data selector](data-selector.html) to choose fields and generate a custom config and commands.

## Defaults

The default includes country, region, local authority district, ward, and 2021 LSOA/MSOA geographies. Postcode and UPRN identifiers and coordinates are retained; postcode termination dates are retained too. Other geography lookups and optional code/rank fields are disabled to reduce database size.

To add a geography, set its `enabled` value to `true` under `lookups`. To add an optional source field, set its `enabled` value to `true` under `datasets.onspd.fields` or `datasets.nsul.fields`. The file already lists the supported geographies and fields. Disabled entries are not prepared or stored.

## What the settings mean

- `lookups` describes a geography name list: whether it is enabled, its output `table`, and the source document and column names. A source entry is `[document filename pattern, code column, name column]`. Multiple entries can combine regional files.
- `datasets.onspd` and `datasets.nsul` describe postcode and UPRN fields. Each entry maps a source column to a database column. `prepared` can rename the intermediate column, `column` changes the database column, and `name_column` changes the name shown in a view.
- `type` sets the database column type. `transform` supports postcode spacing removal and uppercase classification codes.
- `labels` adds extra names, such as OAC group and supergroup. `key` changes the column used to match a code to a name.

Keep the lookup keys stable because the supplement file uses them. Keep the primary identifiers enabled. Postcode geometry also requires the `long` and `lat` source columns.

For example, changing the country lookup's `table` to `nation` creates `nation.csv`, `nation.parquet`, a `nation` database table, and `nation_code` and `nation_name` view columns. Enabling `county` adds its code and names.

## Use a custom configuration

Pass the same configuration to preparation and database creation:

```bash
bash process.sh --dataset all --config mappings.json
bash createdb.sh --dataset all --config mappings.json --output selected-geographies.duckdb
```

After enabling fields or changing source column names, prepare the data again from the original release files. A previously prepared file cannot provide columns that were left out. Existing databases and old, now-unselected lookup files are not changed; unselected files are ignored.

## Size comparison settings

The `benchmark.sh` script compares three geography selections:

- `core`: all name lists and optional fields are disabled; the required IDs and location fields remain.
- `default`: the checked-in settings.
- `full`: all supported name lists and optional fields are enabled.

The comparison requires source files prepared with every supported field, including boundary files. See [database sizes and releases](releases.md).
