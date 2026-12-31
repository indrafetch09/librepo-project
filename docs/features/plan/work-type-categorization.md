# Work Type Categorization Plan (Mapping Library Categories to EPrints Types)

## Goal Description

Categorize the collection items from the reference library UI into **EPrints 3.4.7 (`pub` flavour)**'s two-level metadata model (`type` → sub-types like `thesis_type`, `monograph_type`, `pres_type`), while keeping metadata clean for **Google Scholar**, **OAI-PMH 2.0**, and **browse views** (`/view/type/`).

In EPrints:

- **`type`** (`archives/libuym_archive/cfg/namedsets/eprint`) classifies **what kind of intellectual work** the record is (which controls which metadata fields appear in [`workflows/eprint/default.xml`](../../../archives/libuym_archive/cfg/workflows/eprint/default.xml) and how Google Scholar / OAI-PMH tags it).
- **Sub-type fields** (`thesis_type`, `monograph_type`, `pres_type`) classify the specific subtype inside that category.
- **Physical medium / file format** (e.g. PDF vs print) belongs to the uploaded **Document**, not a separate `type`.

---

## 1. Categorization Matrix

| #   | Reference UI Item              | EPrints `type` (Level 1)                                | Sub-type / Field (Level 2)                                                                                                            | Classification Rationale                                                                                       |
| --- | ------------------------------ | ------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| 1   | **Tugas Akhir**                | `thesis`                                                | `thesis_type`: `diploma` (KTI / LTA D3) or `profesi` (KIA / Laporan Profesi)                                                          | Student final project; already configured in `zz_mvp_fields.pl`                                                |
| 2   | **Skripsi**                    | `thesis`                                                | `thesis_type`: `bachelor`                                                                                                             | S1 final thesis; already configured in `zz_mvp_fields.pl`                                                      |
| 3   | **Tesis**                      | **Exclude (No S2 at UYM)**                              | Remove `masters` from `thesis_type`                                                                                                   | Excluded because Universitas Yatsi Madani does not offer an S2/master's program                                |
| 4   | **Disertasi**                  | **Exclude (No S3 at UYM)**                              | Remove `doctoral` from `thesis_type`                                                                                                  | Excluded because Universitas Yatsi Madani does not offer an S3/doctoral program                                |
| 5   | **Ringkasan Skripsi**          | `thesis` _(or `article`)_                               | Attach as a Document on the `thesis` record (`content = supplemental`), **or** deposit as `article` if published in a student journal | Avoids duplicate bibliographic records for the same thesis                                                     |
| 6   | **Artikel**                    | `article`                                               | Standard article fields (`publication`, `volume`, `number`, `pagerange`, `issn`)                                                      | Already enabled in `namedsets/eprint`                                                                          |
| 7   | **Jurnal**                     | `article`                                               | Put journal title in `publication` field                                                                                              | EPrints deposits individual articles inside a journal, not empty journal shells                                |
| 8   | **Majalah**                    | `article`                                               | Put magazine title in `publication` field                                                                                             | EPrints `article` explicitly covers journals, magazines, and newspapers                                        |
| 9   | **Buletin**                    | `article` _(or `monograph`)_                            | `publication` = bulletin name (if serialized articles) or `monograph_type = working_paper` (if standalone issue)                      | Fits `article` for per-article indexing or `monograph` for full-issue uploads                                  |
| 10  | **Prosiding**                  | `conference_item`                                       | `pres_type`: `paper`, `poster`, `lecture`, `keynote`, `other`                                                                         | Built-in `pub` type with conference fields (`event_title`, `event_location`, `event_dates`)                    |
| 11  | **Buku**                       | **Exclude (`book` not used)**                           | —                                                                                                                                     | Excluded from repository types                                                                                 |
| 12  | **E-Book**                     | **Exclude (`book` not used)**                           | —                                                                                                                                     | Excluded from repository types                                                                                 |
| 13  | **Modul**                      | `teaching_resource`                                     | Built-in `teaching_resource` fields (`publisher`, `date`, `pages`)                                                                    | Built-in `pub` type specifically for modules, lecture notes, and course materials (_Bahan Ajar_)               |
| 14  | **Laporan Penelitian**         | `monograph`                                             | `monograph_type`: `research_report` (or built-in `project_report`)                                                                    | Built-in `pub` type for institutional/research/technical reports (`institution`, `department`, `publisher`)    |
| 15  | **Laporan Magang**             | `monograph`                                             | `monograph_type`: `internship_report` (or built-in `project_report`)                                                                  | Institutional/student report; keeps `thesis` clean for degree-granting final works                             |
| 16  | **Pengajuan Judul Skripsi/TA** | **Exclude from Repository** _(administrative workflow)_ | Keep outside live archive (handled by academic portal / pre-deposit system)                                                           | Title proposals are not completed scholarly works; publishing them would hurt Google Scholar & OAI-PMH quality |

---

## 2. Grouped Hierarchy for EPrints

```mermaid
flowchart TD
    R["Jenis Karya (namedsets/eprint)"]
    R --> T["thesis — Tugas Akhir"]
    T --> T1["diploma: KTI / LTA (D3)"]
    T --> T2["bachelor: Skripsi (S1) + Ringkasan Skripsi"]
    T --> T3["profesi: KIA / Laporan Profesi"]
    T --> T4["other: Lainnya"]

    R --> A["article — Artikel / Jurnal / Majalah / Buletin"]
    R --> C["conference_item — Prosiding"]
    R --> M["monograph — Laporan"]
    M --> M1["research_report: Laporan Penelitian"]
    M --> M2["internship_report: Laporan Magang"]
    M --> M3["technical_report / other"]

    R --> TR["teaching_resource — Modul / Bahan Ajar"]
    R --> O["other — Lainnya"]
```

---

## 3. Recommended Scope Options

### Option A — Full Campus Collection (6 Top-Level Types, Recommended)

Enables every in-scope scholarly category from the reference image without creating redundant/non-scholarly types:

```text
# archives/libuym_archive/cfg/namedsets/eprint
thesis
article
monograph
conference_item
teaching_resource
other
```

- Covers all 11 in-scope scholarly items cleanly with proper workflow forms already built into [`workflows/eprint/default.xml`](../../../archives/libuym_archive/cfg/workflows/eprint/default.xml).
- Excludes **Buku / E-Book (`book`)**, **Tesis (S2)**, **Disertasi (S3)**, and **Pengajuan Judul Skripsi/TA** (with **Multimedia** and **CD/DVD** removed).

### Option B — Minimal MVP (Keep Current 3 Types)

If you want to keep [`namedsets/eprint`](../../../archives/libuym_archive/cfg/namedsets/eprint) at only `article`, `thesis`, `other`:

- **Tugas Akhir, Skripsi, Ringkasan Skripsi** → `thesis` (differentiated via `thesis_type`: `diploma`, `bachelor`, `profesi`, `other`)
- **Artikel, Jurnal, Majalah, Buletin, Prosiding** → `article`
- **Modul, Laporan Penelitian, Laporan Magang** → `other`
- **Buku, E-Book, Tesis (S2), Disertasi (S3), & Pengajuan Judul Skripsi/TA** → excluded from repository

---

## 4. Files to Update (When Executing Option A Later)

No files are changed yet. When approved, implementation only requires archive-level overrides (works in both dev and prod with no Docker image rebuild):

1. [`archives/libuym_archive/cfg/namedsets/eprint`](../../../archives/libuym_archive/cfg/namedsets/eprint) — list the chosen top-level `type` keys.
2. [`archives/libuym_archive/cfg/cfg.d/zz_mvp_fields.pl`](../../../archives/libuym_archive/cfg/cfg.d/zz_mvp_fields.pl) — remove `masters` and `doctoral` from `thesis_type` (`diploma`, `bachelor`, `profesi`, `other`) and tailor `monograph_type` options (`research_report`, `internship_report`, `technical_report`, `working_paper`, `other`).
3. [`archives/libuym_archive/cfg/lang/en/phrases/local.xml`](../../../archives/libuym_archive/cfg/lang/en/phrases/local.xml) — remove `eprint_fieldopt_thesis_type_masters`, `eprint_fieldopt_thesis_type_doctoral`, and "tesis/disertasi" text, and add Indonesian `eprint_typename_*`, `eprint_optdetails_type_*`, and `eprint_fieldopt_monograph_type_*` labels/descriptions.
4. Apply with:
   ```bash
   # Dev
   make reload && make restart && make wait && make views && make test

   # Prod
   git pull && make ENV=prod reload && make ENV=prod restart && make ENV=prod wait && make ENV=prod views && make ENV=prod test
   ```
