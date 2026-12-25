# Provenance — cascade warehouse

`warehouse.duckdb` is not authored here. It is the dimensional export that
[fabulexa-forge](https://github.com/leogodin217/fabulexa_forge) produces from
its published `cascade-coffee-supply` dataset pack, uploaded unchanged as
a release asset of this repo so learners need no Python to obtain it.

| Field | Value |
|---|---|
| Source pack | `cascade-coffee-supply.tar.gz` from forge release `datasets-v13` |
| Source pack sha256 | `0f672e6031b5c491a54548275e921152c7b89ba9e65954ad58f8eedf98a89c6d` (79,853,423 bytes) |
| Producer | fabulexa-forge, `main` @ `697c22fb` |
| Emit | `base_format_version` 20 |
| Command | `fabulexa-forge export ./bundle ./dimensional.yaml cascade.duckdb --fmt duckdb` (run in the extracted pack) |
| Warehouse sha256 | `de12a2e201f7dc81fafbd580ef065057007809c7367fc2e80c9a8cf55802502a` |
| Warehouse size | 33,042,432 bytes, 56 tables |
| Companion README sha256 | `ad0870cbcd97e8897dde759aead7d4afa909e5bd6cd1c7baf6a83e5ed0d3a794` |
| Companion manifest sha256 | `035ebc203e45db7103b88ee7d072dbd66191a98f8d3ec916ebd22c2fac3a549d` |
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
