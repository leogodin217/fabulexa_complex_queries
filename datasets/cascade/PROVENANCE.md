# Provenance — cascade warehouse

`warehouse.duckdb` is not authored here. It is the dimensional export that
[fabulexa-forge](https://github.com/leogodin217/fabulexa_forge) produces from
its published `cascade-coffee-supply` dataset pack, uploaded unchanged as
a release asset of this repo so learners need no Python to obtain it.

| Field | Value |
|---|---|
| Source pack | `cascade-coffee-supply.tar.gz` from forge release `datasets-v12` |
| Source pack sha256 | `fc54e7ef9c3a176c985936843a450c35bbb56b94981482c939806cc2e710e3ca` (79,854,713 bytes) |
| Producer | fabulexa-forge, `main` @ `7b37190a` |
| Emit | `base_format_version` 20 |
| Command | `fabulexa-forge export ./bundle ./dimensional.yaml cascade.duckdb --fmt duckdb` (run in the extracted pack) |
| Warehouse sha256 | `fb9b24ce199db1b1f0a8e52f5f81f1f68dd0e92214314ae46049d96d48af15ec` |
| Warehouse size | 32,256,000 bytes, 56 tables |
| Companion README sha256 | `65996ce6028da684845c92ba418d8e04fda551299f6f5683d544c20520e5de02` |
| Companion manifest sha256 | `d70f222561e8a8a44062b6d083fc41f4af4a3c0d72daeb3b94beeefc1ed121c8` |
| Release asset | `cascade-v1` / `cascade.duckdb` |

Two companion files forge wrote with the export sit beside this file, copied
verbatim:

- `README.md` — the companion README (`cascade-dimensional-readme.md`): the
  data dictionary and forge's own introduction to the data.
- `cascade-dimensional-manifest.json` — the machine-readable companion manifest
  the README points to.

To regenerate: `fabulexa-forge datasets get cascade-coffee-supply` (it verifies
the pack sha256 above), then run the command above in the extracted directory.
DuckDB files are not byte-reproducible across runs, so a regenerated warehouse
gets a new sha256 and a new release tag: update `setup.sh`, `setup.bat` and
this file, and run every query in `exercises/cascade/*/solution.md` through
`scripts/check-answer.sh` before publishing.
