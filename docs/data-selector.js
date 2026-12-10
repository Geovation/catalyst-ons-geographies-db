const postcodesControl = document.querySelector("#dataset-postcodes");
    const uprnsControl = document.querySelector("#dataset-uprns");
    const geographyRows = document.querySelector("#geography-rows");
    const optionalFields = document.querySelector("#optional-fields");
    const boundaryControl = document.querySelector("#boundaries");
    const filterControl = document.querySelector("#filter");
    const downloadConfigButton = document.querySelector("#download-config");
    const copyIconButtons = [...document.querySelectorAll(".copy-icon-btn")];
    const notice = document.querySelector("#notice");
    let sourceMapping;
    let selectedLookups = {};
    let selectedOptionalFields = {};

    const lookupDescriptions = {
      country: "Countries of the United Kingdom: England, Northern Ireland, Scotland, and Wales.",
      county: "Two-tier non-metropolitan county councils in England.",
      county_electoral_division: "County electoral divisions (CEDs) used to elect county councillors.",
      local_authority_district: "Unitary authorities, metropolitan districts, non-metropolitan districts, and London boroughs.",
      ward: "Electoral wards and divisions across local authorities.",
      region: "Former Government Office Regions of England (e.g. North West, South West, London).",
      westminster_parliamentary_constituency: "Parliamentary voting constituencies for UK general elections.",
      built_up_area_24: "2024 settlements and urban extents with residential or commercial buildings.",
      rural_urban_11: "2011 census rural and urban classification indicators for postcodes.",
      health_area: "Strategic health authorities and regional health administrations.",
      european_electoral_region: "Former European parliamentary electoral regions.",
      travel_to_work_area: "Self-contained labour market commuting areas where most residents live and work.",
      international_territorial_level: "International Territorial Level (ITL / LAU1) regions for sub-national economic reporting.",
      national_park: "Designated national parks across England, Wales, and Scotland.",
      lower_super_output_area_21: "2021 Lower Layer Super Output Areas in England and Wales (~1,500 residents), plus Scottish Data Zones.",
      middle_super_output_area_21: "2021 Middle Layer Super Output Areas in England and Wales (~7,500 residents), plus Scottish Intermediate Zones.",
      sub_integrated_care_board: "NHS Sub-Integrated Care Board Locations in England and local health boards in Wales.",
      rural_urban_21: "2021 census rural and urban classification indicators and settlement descriptions.",
      output_area_classification_21: "2021 Census Output Area Classification socio-demographic supergroup, group, and subgroup labels.",
      local_enterprise_partnership: "Local Enterprise Partnerships (LEPs) for business and local economic development.",
      police_force_area: "Territorial police force areas across England, Wales, Scotland, and Northern Ireland."
    };

    const optionalFieldDescriptions = {
      oa11cd: "2011 Census Output Area code (smallest census geography, ~300 residents).",
      lsoa11cd: "2011 Census Lower Layer Super Output Area code (~1,500 residents).",
      msoa11cd: "2011 Census Middle Layer Super Output Area code (~7,500 residents).",
      oa21cd: "2021 Census Output Area code (~300 residents).",
      imd25ind: "Relative deprivation rank from the English Index of Multiple Deprivation (IMD).",
      wz11cd: "2011 Workplace Zone code for workplace population statistics.",
      buasd11cd: "Legacy 2011 built-up area subdivision code (blank in modern releases)."
    };

    function titleFromKey(key) {
      return key.replace(/_21$/, " (2021)").replace(/_24$/, " (2024)")
        .replaceAll("_", " ").replace(/\b[a-z]/g, letter => letter.toUpperCase());
    }

    function databaseColumn(field, lookup) {
      return field.column || `${lookup.table}_code`;
    }

    function viewNameColumn(field, column) {
      return field.name_column || `${column.replace(/_(code|indicator)$/, "")}_name`;
    }

    function selectedDataset() {
      const hasPostcodes = postcodesControl.checked;
      const hasUprns = uprnsControl.checked;
      if (hasPostcodes && hasUprns) return "all";
      if (hasPostcodes) return "onspd";
      return "nsul";
    }

    function sourceLabel(source) {
      return source === "onspd" ? "Postcodes" : "UPRNs";
    }

    function activeSources() {
      const dataset = selectedDataset();
      return dataset === "all" ? ["onspd", "nsul"] : [dataset];
    }

    function createCell(className, text) {
      const cell = document.createElement("td");
      if (className) cell.className = className;
      cell.textContent = text;
      return cell;
    }

    function renderGeographies() {
      if (!sourceMapping) return;
      const sources = activeSources();
      const filterText = filterControl.value.trim().toLowerCase();
      const rows = [];

      for (const [key, lookup] of Object.entries(sourceMapping.lookups)) {
        const availableSources = sources.filter(source => lookup[source]);
        const fields = sources.flatMap(source => sourceMapping.datasets[source].fields
          .filter(field => field.lookup === key)
          .map(field => ({ source, field })));
        const descText = lookupDescriptions[key] || "";
        if (!fields.length || !`${key} ${lookup.table} ${descText}`.toLowerCase().includes(filterText)) continue;

        const row = document.createElement("tr");
        const name = document.createElement("td");
        name.className = "geo-name";
        name.append(document.createTextNode(titleFromKey(key)));
        const keyLabel = document.createElement("span");
        keyLabel.className = "geo-key";
        keyLabel.textContent = key;
        name.append(keyLabel);

        if (descText) {
          const desc = document.createElement("span");
          desc.className = "geo-desc";
          desc.textContent = descText;
          name.append(desc);
        }
        row.append(name);

        const sourcesCell = document.createElement("td");
        const sourceTags = document.createElement("div");
        sourceTags.className = "source-tags";
        for (const source of ["onspd", "nsul"]) {
          const tag = document.createElement("span");
          tag.className = `source-tag${availableSources.includes(source) ? "" : " unavailable"}`;
          tag.textContent = sourceLabel(source);
          sourceTags.append(tag);
        }
        sourcesCell.append(sourceTags);
        row.append(sourcesCell);

        const fieldsCell = document.createElement("td");
        fieldsCell.className = "fields";
        for (const { source, field } of fields) {
          const column = databaseColumn(field, lookup);
          const type = (field.type || "VARCHAR").replace(" PRIMARY KEY", "");
          const code = document.createElement("span");
          code.className = "field-line";
          code.textContent = `${sourceLabel(source)}: ${column} `;
          const codeType = document.createElement("span");
          codeType.className = "field-type";
          codeType.textContent = `(${type})`;
          code.append(codeType);
          fieldsCell.append(code);
          if (!lookup[source]) continue;
          const nameLine = document.createElement("span");
          nameLine.className = "field-line";
          nameLine.textContent = `${viewNameColumn(field, column)} (VARCHAR)`;
          fieldsCell.append(nameLine);
        }
        row.append(fieldsCell);

        const includeCell = document.createElement("td");
        includeCell.className = "include-box";
        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        checkbox.checked = selectedLookups[key] ?? lookup.enabled;
        checkbox.setAttribute("aria-label", `Include ${titleFromKey(key)}`);
        checkbox.addEventListener("change", () => {
          selectedLookups[key] = checkbox.checked;
          updateOutput();
        });
        includeCell.append(checkbox);
        row.append(includeCell);
        rows.push(row);
      }

      geographyRows.replaceChildren(...rows);
      if (!rows.length) {
        const row = document.createElement("tr");
        const cell = createCell("empty-state", "No matching fields.");
        cell.colSpan = 4;
        row.append(cell);
        geographyRows.append(row);
      }
    }

    function renderOptionalFields() {
      if (!sourceMapping) return;
      const items = [];
      for (const source of activeSources()) {
        for (const field of sourceMapping.datasets[source].fields) {
          if (field.lookup || field.enabled !== false) continue;
          const id = `${source}:${field.source}`;
          const label = document.createElement("label");
          label.className = "optional-item";
          const checkbox = document.createElement("input");
          checkbox.type = "checkbox";
          checkbox.checked = selectedOptionalFields[id] ?? false;
          checkbox.addEventListener("change", () => {
            selectedOptionalFields[id] = checkbox.checked;
            updateOutput();
          });
          const text = document.createElement("span");
          const name = document.createElement("span");
          name.className = "optional-name";
          name.textContent = `${titleFromKey(field.column || field.source)} (${sourceLabel(source)})`;
          const meta = document.createElement("span");
          meta.className = "optional-meta";
          meta.textContent = `${field.source} -> ${field.column || field.source} (${field.type || "VARCHAR"})`;
          text.append(name, meta);
          if (optionalFieldDescriptions[field.source]) {
            const desc = document.createElement("span");
            desc.className = "optional-desc";
            desc.textContent = optionalFieldDescriptions[field.source];
            text.append(desc);
          }
          label.append(checkbox, text);
          items.push(label);
        }
      }
      optionalFields.replaceChildren(...items);
    }

    function buildSelectedMapping() {
      const config = structuredClone(sourceMapping);
      for (const [key, lookup] of Object.entries(config.lookups)) {
        lookup.enabled = selectedLookups[key] ?? lookup.enabled;
      }
      for (const [source, dataset] of Object.entries(config.datasets)) {
        for (const field of dataset.fields) {
          if (!field.lookup && Object.hasOwn(field, "enabled")) {
            field.enabled = selectedOptionalFields[`${source}:${field.source}`] ?? field.enabled;
          }
        }
      }
      return config;
    }

    function updateOutput() {
      if (!sourceMapping) return;
      const dataset = selectedDataset();
      const boundaryArgs = boundaryControl.checked ? " --with-boundaries" : "";
      const configFile = "selected-geographies.json";
      const outputFile = `ons-${dataset}-selected${boundaryControl.checked ? "-boundaries" : ""}.duckdb`;
      const downloadCommand = `bash download.sh --dataset ${dataset}${boundaryArgs}`;
      const processCommand = `bash process.sh --dataset ${dataset}${boundaryArgs} --config ${configFile}`;
      const buildCommand = `bash createdb.sh --dataset ${dataset}${boundaryArgs} --config ${configFile} --output ${outputFile}`;
      document.querySelector("#download-command").textContent = downloadCommand;
      document.querySelector("#process-command").textContent = processCommand;
      document.querySelector("#build-command").textContent = buildCommand;

      const activeSourceNames = activeSources();
      const selectedMapping = buildSelectedMapping();
      const enabledLookups = Object.entries(selectedMapping.lookups).filter(([key, lookup]) =>
        lookup.enabled && activeSourceNames.some(source => lookup[source] &&
          selectedMapping.datasets[source].fields.some(field => field.lookup === key))).length;
      const enabledExtras = Object.entries(selectedOptionalFields).filter(([fieldKey, enabled]) =>
        enabled && activeSourceNames.includes(fieldKey.split(":")[0])).length;
      const datasetLabel = dataset === "all" ? "Postcodes + UPRNs" : sourceLabel(dataset);
      document.querySelector("#selection-summary").textContent =
        `${datasetLabel} · ${enabledLookups} name lookups · ${enabledExtras} optional fields${boundaryControl.checked ? " · boundaries" : ""}`;
      downloadConfigButton.disabled = false;
    }

    function showMapping(config) {
      try {
        if (!config.lookups || !config.datasets) throw new Error("Missing lookups or datasets.");
        sourceMapping = config;
        selectedLookups = {};
        selectedOptionalFields = {};
        renderGeographies();
        renderOptionalFields();
        updateOutput();
      } catch (error) {
        notice.textContent = "Could not load geography definitions.";
      }
    }

    function handleDatasetToggle(e) {
      if (!postcodesControl.checked && !uprnsControl.checked) {
        e.target.checked = true;
        notice.textContent = "At least one dataset (Postcodes or UPRNs) must be selected.";
        return;
      }
      notice.textContent = "";
      renderGeographies();
      renderOptionalFields();
      updateOutput();
    }

    postcodesControl.addEventListener("change", handleDatasetToggle);
    uprnsControl.addEventListener("change", handleDatasetToggle);
    boundaryControl.addEventListener("change", updateOutput);
    filterControl.addEventListener("input", renderGeographies);

    downloadConfigButton.addEventListener("click", () => {
      const file = new Blob([JSON.stringify(buildSelectedMapping(), null, 2) + "\n"], { type: "application/json" });
      const link = document.createElement("a");
      link.href = URL.createObjectURL(file);
      link.download = "selected-geographies.json";
      link.click();
      URL.revokeObjectURL(link.href);
      notice.textContent = "Selected configuration downloaded.";
    });

    copyIconButtons.forEach(btn => {
      btn.addEventListener("click", async () => {
        const targetId = btn.getAttribute("data-target");
        const targetEl = document.querySelector("#" + targetId);
        if (!targetEl) return;
        const text = targetEl.textContent.trim();
        try {
          await navigator.clipboard.writeText(text);
          notice.textContent = "Copied to clipboard: " + text;
        } catch {
          // Fallback if clipboard API restricted
          const ta = document.createElement("textarea");
          ta.value = text;
          document.body.append(ta);
          ta.select();
          document.execCommand("copy");
          ta.remove();
          notice.textContent = "Copied to clipboard: " + text;
        }
      });
    });

    // Bundled fallback config ensures the selector always works, even on GitHub Pages or file:// origins
    const defaultBundledMapping = {"lookups": {"country": {"enabled": true, "table": "country", "onspd": [["CTRY Country names and codes *", "CTRY25CD", "CTRY25NM"]], "nsul": [["CTRY*", "CTRY25CD", "CTRY25NM"]]}, "county": {"enabled": false, "table": "county", "onspd": [["CTY County names and codes*", "CTY25CD", "CTY25NM"]], "nsul": [["CTY*", "CTY25CD", "CTY25NM"]]}, "county_electoral_division": {"enabled": false, "table": "county_electoral_division", "onspd": [["CED County Electoral Division names and codes*", "CED25CD", "CED25NM"]], "nsul": [["CED*", "CED25CD", "CED25NM"]]}, "local_authority_district": {"enabled": true, "table": "local_authority_district", "onspd": [["LAD Local Authority District names and codes*", "LAD25CD", "LAD25NM"]], "nsul": [["LAD*", "LAD25CD", "LAD25NM"]]}, "ward": {"enabled": true, "table": "ward", "onspd": [["WD Ward names and codes*", "WD26CD", "WD26NM"]], "nsul": [["WD Ward*", "WD26CD", "WD26NM"]]}, "region": {"enabled": true, "table": "region", "onspd": [["RGN Region names and codes *", "RGN25CD", "RGN25NM"]], "nsul": [["RGN*", "RGN25CD", "RGN25NM"]]}, "westminster_parliamentary_constituency": {"enabled": false, "table": "westminster_parliamentary_constituency", "onspd": [["PCON Westminster Parliamentary Constituency names and codes*", "PCON24CD", "PCON24NM"]], "nsul": [["PCON*", "PCON24CD", "PCON24NM"]]}, "built_up_area_24": {"enabled": false, "table": "built_up_area", "onspd": [["BUA Built Up Area names and codes*", "BUA24CD", "BUA24NM"]], "nsul": [["BUA*", "BUA24CD", "BUA24NM"]]}, "rural_urban_11": {"enabled": false, "table": "rural_urban_11_indicator", "key": "indicator", "onspd": [["RUC11 Rural Urban (2011) Indicator names and codes*", "RU11IND", "RU11NM"]]}, "health_area": {"enabled": false, "table": "health_area", "nsul": [["HLTH*", "HLTHAUCD", "HLTHAUNM"]]}, "european_electoral_region": {"enabled": false, "table": "european_electoral_region", "nsul": [["EER*", "EER10CD", "EER10NM"]]}, "travel_to_work_area": {"enabled": false, "table": "travel_to_work_area", "nsul": [["TTWA*", "TTWA11CD", "TTWA11NM"]]}, "international_territorial_level": {"enabled": false, "table": "international_territorial_level", "nsul": [["ITL125_*", "LAU125CD", "LAU125NM"]]}, "national_park": {"enabled": false, "table": "national_park", "nsul": [["NPARK*", "NPARK16CD", "NPARK16NM"]]}, "lower_super_output_area_21": {"enabled": true, "table": "lower_super_output_area_21", "nsul": [["LSOA21*EW*", "LSOA21CD", "LSOA21NM"], ["LSOA21*SC*", "DZ22CD", "DZ22NM"]]}, "middle_super_output_area_21": {"enabled": true, "table": "middle_super_output_area_21", "nsul": [["MSOA21*EW*", "MSOA21CD", "MSOA21NM"], ["MSOA21*SC*", "IZ22CD", "IZ22NM"]]}, "sub_integrated_care_board": {"enabled": false, "table": "sub_integrated_care_board", "nsul": [["SICBL*", "SICBL26CD", "SICBL26NM"]]}, "rural_urban_21": {"enabled": false, "table": "rural_urban_21_indicator", "key": "indicator", "nsul": [["RUC21*", "RUC21IND", "RUC21DESC"]]}, "output_area_classification_21": {"enabled": false, "table": "output_area_classification_21", "nsul": [["OAC21*", "OAC21IND", "Subgroup"]], "labels": {"group_name": "Group", "supergroup_name": "Supergroup"}}, "local_enterprise_partnership": {"enabled": false, "table": "local_enterprise_partnership", "nsul": [["LEP*", "LEP21CD", "LEP21NM"]]}, "police_force_area": {"enabled": false, "table": "police_force_area", "nsul": [["PFA*", "PFA23CD", "PFA23NM"]]}}, "datasets": {"onspd": {"table": "postcodes", "fields": [{"source": "pcds", "column": "postcode", "type": "VARCHAR PRIMARY KEY", "transform": "postcode"}, {"source": "doterm", "column": "date_of_termination", "type": "VARCHAR"}, {"source": "cty26cd", "prepared": "cty25cd", "lookup": "county"}, {"source": "ced25cd", "lookup": "county_electoral_division"}, {"source": "lad26cd", "prepared": "lad25cd", "lookup": "local_authority_district"}, {"source": "wd26cd", "prepared": "wd25cd", "lookup": "ward"}, {"source": "east1m", "column": "easting", "type": "INTEGER"}, {"source": "north1m", "column": "northing", "type": "INTEGER"}, {"source": "ctry26cd", "prepared": "ctry25cd", "lookup": "country"}, {"source": "rgn26cd", "prepared": "rgn25cd", "lookup": "region"}, {"source": "pcon24cd", "lookup": "westminster_parliamentary_constituency"}, {"source": "oa11cd", "column": "output_area_11_code", "enabled": false}, {"source": "lsoa11cd", "column": "lower_super_output_area_11_code", "enabled": false}, {"source": "msoa11cd", "column": "middle_super_output_area_11_code", "enabled": false}, {"source": "bua24cd", "lookup": "built_up_area_24", "column": "built_up_area_24_code", "name_column": "built_up_area_name"}, {"source": "ruc11ind", "lookup": "rural_urban_11", "column": "rural_urban_11_code"}, {"source": "imd25ind", "prepared": "imd20ind", "column": "index_multiple_deprivation_rank", "type": "INTEGER", "enabled": false}, {"source": "oa21cd", "column": "output_area_21_code", "enabled": false}, {"source": "lsoa21cd", "lookup": "lower_super_output_area_21"}, {"source": "msoa21cd", "lookup": "middle_super_output_area_21"}, {"source": "long", "column": "longitude", "type": "DOUBLE"}, {"source": "lat", "column": "latitude", "type": "DOUBLE"}]}, "nsul": {"table": "uprns", "fields": [{"source": "uprn", "column": "uprn", "type": "UBIGINT PRIMARY KEY"}, {"source": "pcds", "column": "postcode", "type": "VARCHAR", "transform": "postcode"}, {"source": "gridgb1e", "column": "easting", "type": "DOUBLE"}, {"source": "gridgb1n", "column": "northing", "type": "DOUBLE"}, {"source": "cty26cd", "lookup": "county"}, {"source": "ced25cd", "lookup": "county_electoral_division"}, {"source": "lad26cd", "lookup": "local_authority_district"}, {"source": "wd26cd", "lookup": "ward"}, {"source": "ctry26cd", "lookup": "country"}, {"source": "rgn26cd", "lookup": "region"}, {"source": "pcon24cd", "lookup": "westminster_parliamentary_constituency"}, {"source": "oa21cd", "column": "output_area_21_code", "enabled": false}, {"source": "lsoa21cd", "lookup": "lower_super_output_area_21"}, {"source": "msoa21cd", "lookup": "middle_super_output_area_21"}, {"source": "bua24cd", "lookup": "built_up_area_24", "column": "built_up_area_24_code", "name_column": "built_up_area_name"}, {"source": "ruc21ind", "lookup": "rural_urban_21", "column": "rural_urban_21_indicator"}, {"source": "imd25ind", "column": "index_multiple_deprivation_rank", "type": "INTEGER", "enabled": false}, {"source": "hlth19cd", "lookup": "health_area"}, {"source": "eer20cd", "lookup": "european_electoral_region"}, {"source": "ttwa15cd", "lookup": "travel_to_work_area"}, {"source": "itl25cd", "lookup": "international_territorial_level"}, {"source": "npark16cd", "lookup": "national_park"}, {"source": "wz11cd", "column": "workplace_zone_11_code", "enabled": false}, {"source": "sicbl26cd", "lookup": "sub_integrated_care_board"}, {"source": "buasd11cd", "column": "built_up_area_subdivision_11_code", "enabled": false}, {"source": "oac21ind", "lookup": "output_area_classification_21", "column": "output_area_classification_21_indicator", "transform": "upper"}, {"source": "lep21cd1", "lookup": "local_enterprise_partnership", "column": "local_enterprise_partnership_1_code"}, {"source": "lep21cd2", "lookup": "local_enterprise_partnership", "column": "local_enterprise_partnership_2_code"}, {"source": "pfa23cd", "lookup": "police_force_area"}]}}};

    if (location.protocol === "file:") {
      showMapping(defaultBundledMapping);
    } else {
      fetch("../mappings.json")
        .then(response => {
          if (!response.ok) throw new Error("Status " + response.status);
          return response.json();
        })
        .then(showMapping)
        .catch(() => {
          // If relative path fails (e.g. GitHub Pages root or custom deployment), use bundled configuration
          showMapping(defaultBundledMapping);
        });
    }
