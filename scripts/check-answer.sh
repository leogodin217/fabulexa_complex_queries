#!/usr/bin/env bash
# Check your answer to an exercise, and say in plain words what is right and
# what is not. It does not show the answer.
#   scripts/check-answer.sh <dataset> <exercise>              # checks my_query.sql
#   scripts/check-answer.sh <dataset> <exercise> <query.sql>  # checks another file
# <exercise> is the number of the exercise (01) or the name of its folder.
# Exits 0 only when everything is right.
# Needs: the duckdb CLI on PATH; datasets/<dataset>/setup.sh run once.
set -euo pipefail
cd "$(dirname "$0")/.."
[ $# -ge 2 ] || { echo "usage: scripts/check-answer.sh <dataset> <exercise> [query.sql]" >&2; exit 2; }
dataset=$1; exercise=$2
db="datasets/$dataset/warehouse.duckdb"
folder=""
for f in "exercises/$dataset/$exercise" "exercises/$dataset/$exercise"-*; do
  if [ -d "$f" ]; then folder=$f; break; fi
done
[ -n "$folder" ] || { echo "no exercise $exercise in exercises/$dataset" >&2; exit 2; }
check="exercises/$dataset/checks/$(basename "$folder").sql"
query=${3:-$folder/my_query.sql}
command -v duckdb > /dev/null || { echo "duckdb is not installed, or not on your PATH: see exercises/$dataset/README.md" >&2; exit 2; }
[ -f "$db" ] || { echo "no $db - run datasets/$dataset/setup.sh first" >&2; exit 2; }
[ -f "$check" ] || { echo "no $check" >&2; exit 2; }
[ -f "$query" ] || { echo "no such file: $query" >&2; exit 2; }

answer=$(mktemp)
trap 'rm -f "$answer"' EXIT
echo "Checking $query"
echo
if ! duckdb -readonly -jsonlines "$db" < "$query" > "$answer"; then
  echo
  echo "DuckDB could not run your query. Its message is above. The ^ points at the place where it stopped."
  exit 1
fi
if ! output=$({ echo "set variable answer_file = '$answer';"; cat "$check"; } | duckdb -readonly "$db" 2>&1); then
  echo "Your query runs, but I cannot read its result. Keep only the query in the file: no second query, and no lines that begin with a dot."
  echo "If that is so already, the fault is in the check and not in your query. DuckDB said:"
  grep -m 1 -i 'error' <<< "$output" || true
  exit 1
fi
printf '%s\n' "$output"
grep -q '^All right\.' <<< "$output"
