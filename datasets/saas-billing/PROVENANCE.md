# Provenance — saas-billing warehouse

`warehouse.duckdb` is not authored here. It is the dimensional export that
[fabulexa-forge](https://github.com/leogodin217/fabulexa_forge) produces from
its published `saas-billing` dataset pack, uploaded unchanged as a release
asset of this repo so learners need no Python to obtain it.

| Field | Value |
|---|---|
| Source pack | `saas-billing.tar.gz` from forge release `datasets-v13` |
| Source pack sha256 | `6f0123a63c2f513a01d6034f1d9717afef2fe0c767700384a96a1248515571da` (62,702,181 bytes) |
| Producer | fabulexa-forge 0.0.1 @ `dd2f9170` |
| Emit | `base_format_version` 20, `emit.sidecar_sha256` `e356db3e81e84fae931918ea98599ef93aa2cf33df5b8b4925fc9d11114f7563` |
| Command | `fabulexa-forge export ./bundle ./dimensional.yaml saas-billing.duckdb --fmt duckdb` (run in the extracted pack) |
| Warehouse sha256 | `c36d078979219689d59bc78b98987482beea0b098590efc75192fdb2e0d70842` |
| Warehouse size | 60,043,264 bytes |
| Release asset | `saas-billing-v4` / `saas-billing.duckdb` |

Two companion files forge wrote with the export sit beside this file, copied
verbatim:

- `README.md` — the companion README (`saas-billing-dimensional-readme.md`):
  the data dictionary and the billing spec the exercises implement.
- `saas-billing-dimensional-manifest.json` — the machine-readable companion
  manifest the README points to. It is the only place the warehouse records
  its foreign-key-style links (`columns[].references`); the export declares no
  constraints.

The command writes the output as `saas-billing.duckdb` rather than the pack's
suggested `saas-billing-warehouse.duckdb` because the companion files are named
after the database stem, and the README refers to the manifest by that name.

To regenerate: check out forge's tag `datasets-v13` (another version of forge
gets another pack), run `fabulexa-forge datasets get saas-billing` (it verifies
the pack sha256 above), then the command above in the extracted directory.
DuckDB files are not byte-reproducible across runs, so a regenerated warehouse
gets a new sha256 and a new release tag. Re-vendoring from a new pack can
change the data, so grade every tier's `inherited.sql` against its reference
with `scripts/check.sh` before publishing; all must be `EQUAL`.
