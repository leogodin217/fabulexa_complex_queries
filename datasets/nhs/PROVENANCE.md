# Provenance — nhs warehouse

`warehouse.duckdb` is not authored here. It is the dimensional export that
[fabulexa-forge](https://github.com/leogodin217/fabulexa_forge) produces from
its published `nhs` dataset pack, uploaded unchanged as a release asset of
this repo so learners need no Python to obtain it.

| Field | Value |
|---|---|
| Source pack | `nhs.tar.gz` from forge release `datasets-v13` |
| Source pack sha256 | `233657d7e3d07a934128b0702f3929c09c156f98be49f64ae47014229cb5dc34` (16,512,893 bytes) |
| Producer | fabulexa-forge 0.0.1 @ `dd2f9170` |
| Emit | `base_format_version` 20, `emit.sidecar_sha256` `61b214ba807d9108486c83e30b712c0ec2083e4403f34c8550f7451cdcf1b945` |
| Command | `fabulexa-forge export ./bundle ./dimensional.yaml dimensional.duckdb --fmt duckdb` (run in the extracted pack) |
| Warehouse sha256 | `a891d0056e36a462465012de7febed32279106774d2dbf9e49ef1a18aeb6a17d` |
| Warehouse size | 20,721,664 bytes |
| Companion README sha256 | `ffeb94eaa6a7de4af25d060a8075e95b4d3a734f856c54c14812730f7ba7c25b` (85,353 bytes) |
| Companion manifest sha256 | `61a36f9f304ff9bb9181e84163c2b6f14f9d9b4a6269d35f0c912ed6f10c3264` (285,782 bytes) |
| Release asset | `nhs-v2` / `nhs.duckdb` |

Two companion files forge wrote with the export sit beside this file, copied
verbatim:

- `README.md` — the companion README (`dimensional-dimensional-readme.md`):
  the data dictionary, the NHS metric catalog with national targets, the
  performance-pack reference-query spec, the pinned ambiguities and the known
  traps. It is the authoritative spec the `exercises/nhs/` track implements.
- `dimensional-dimensional-manifest.json` — the machine-readable companion
  manifest the README points to, kept under its exported name because the
  README references it by that name (the export's database stem was
  `dimensional`, so the companions are named `dimensional-dimensional-*`;
  only the readme is renamed, to `README.md`, matching the saas-billing
  layout). It is the only place the warehouse records its foreign-key-style
  links (`columns[].references`); the export declares no constraints.

Known-good facts verified at copy time (2026-12-24): 36 tables;
`dim_patient` 51,209 versions / 15,359 patients / 15,359 current
(`valid_to IS NULL`) / 76 deceased; `[patient_id, valid_from]` has zero
duplicates; as-of joins resolve 1:1 on all 9,580 bookings.

To regenerate: check out forge's tag `datasets-v13` (another version of forge
gets another pack), run `fabulexa-forge datasets get nhs` (it verifies the pack
sha256 above), then the command above in the extracted directory. DuckDB files
are not byte-reproducible across runs, so a regenerated warehouse gets a new
sha256 and a new release tag — update `setup.sh` / `setup.bat` and this file,
and re-verify the exercise track (`exercises/nhs/`) against the new data
before publishing.
