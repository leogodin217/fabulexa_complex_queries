# Provenance — cascade warehouse

`warehouse.duckdb` is not authored here. It is the dimensional export that
[fabulexa-forge](https://github.com/leogodin217/fabulexa_forge) produces from
its published `cascade-coffee-supply` dataset pack, uploaded unchanged as
a release asset of this repo so learners need no Python to obtain it.

| Field | Value |
|---|---|
| Source pack | `cascade-coffee-supply.tar.gz` from forge release `datasets-v14` |
| Source pack sha256 | `517aaa6e7077f8f8dabc2ac13846eb0df183e03bf6e5d0dd2dea2e8d598f4d28` (79,418,668 bytes) |
| Producer | fabulexa-forge @ `e1e59b08` |
| Emit | `base_format_version` 20 |
| Command | `fabulexa-forge export ./bundle ./dimensional.yaml cascade.duckdb --fmt duckdb` (run in the extracted pack) |
| Warehouse sha256 | `55223233741a4e681f5227eabc5a8304db93855589d13365971d63b845cff8d6` |
| Warehouse size | 32,518,144 bytes, 56 tables |
| Companion README sha256 | `6e9de43051fda74bd25e18b12d0649cc19f5ccc33118e0a62ff3d00fbaccf5b3` |
| Companion manifest sha256 | `9097bd39ee4348468bff215eea8b8b629d6ec958e0f826ebfc3fad20c8c97a6f` |
| Release asset | `cascade-v2` / `cascade.duckdb` |

Two companion files forge wrote with the export sit beside this file, copied
verbatim:

- `README.md` — the companion README (`cascade-dimensional-readme.md`): the
  data dictionary and forge's own introduction to the data.
- `cascade-dimensional-manifest.json` — the machine-readable companion manifest
  the README points to.

To regenerate: check out forge's tag `datasets-v14` (another version of forge
gets another pack), run `fabulexa-forge datasets get cascade-coffee-supply` (it
verifies the pack sha256 above), then the command above in the extracted directory.
DuckDB files are not byte-reproducible across runs, so a regenerated warehouse
gets a new sha256 and a new release tag: update `setup.sh`, `setup.bat` and
this file, and run every query in `exercises/cascade/*/solution.md` through
`scripts/check-answer.sh` before publishing.
