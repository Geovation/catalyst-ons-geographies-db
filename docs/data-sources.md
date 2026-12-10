# Data sources and coverage

This project combines ONS geography codes and names with postcode or property identifiers. The source files are maintained by the Office for National Statistics (ONS); releases can have different dates and geographic coverage.

## Sources

| Source | What it contains | Database view |
| --- | --- | --- |
| ONS Postcode Directory (ONSPD) | Postcodes, coordinates, end dates, and geography codes | `vw_postcodes` |
| National Statistics UPRN Lookup (NSUL) | UPRNs linked to postcodes, coordinates, and geography codes | `vw_uprns` |
| LSOA/MSOA boundaries | Optional 2021 England and Wales map polygons | `lower_super_output_area`, `middle_super_output_area` |

A UPRN is a Unique Property Reference Number assigned to a location. NSUL is a geography lookup, not a full address directory, and it does not guarantee UK-wide coverage. ONSPD gives approximate postcode locations; its coordinates are not precise property locations.

## Geography terms

- A geography **code** identifies an area, such as a country, ward, or statistical area.
- A **name lookup** connects those codes to readable names. The database uses it to add names to postcode and UPRN views.
- Lower and Middle Layer Super Output Areas (LSOAs and MSOAs) are statistical areas. The optional boundary files in this project cover England and Wales only.
- Scotland uses Data Zones and Intermediate Zones for the equivalent 2021 statistical fields. NSUL supplies their codes and names.

Codes are stored as text so leading zeros are preserved. If a code has no matching name in the selected source data, the record remains in the view and its name is empty.

## Coverage and limitations

The configured downloads use the August 2026 ONSPD release, the September 2026 NSUL release, and 2021 England and Wales boundaries. Geography codes can change over time, so use releases from compatible periods when combining the data.

Some NSUL documents do not provide names for output areas or workplace zones. Those fields remain codes only when enabled. The NSUL guide says the older built-up-area-subdivision field is blank, so this project does not invent values for it. Scotland has its own rural/urban codes. The Output Area Classification (OAC) lookup includes subgroup, group, and supergroup names.

The maintained file `data/source/nsul-geography-supplements.csv` fills documented missing or unallocated codes. Names in the NSUL archive take precedence over names in this file.

## Data terms

The repository code uses the MIT License. Dataset use and redistribution are governed separately by the source providers. Check the terms for the exact release before publishing a database that contains source data, especially NSUL data. The scripts do not grant rights to redistribute source files.
