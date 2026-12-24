#!/usr/bin/env bash
# Check your answer to an exercise, and say in plain words what is right and
# what is not. It does not show the answer.
#   scripts/check-answer.sh <dataset> <exercise>              # checks my_query.sql
#   scripts/check-answer.sh <dataset> <exercise> <query.sql>  # checks another file
# <exercise> is the number of the exercise (01) or the name of its folder.
# An exercise with a query for each step has numbered files (1-name.sql, 2a-name.sql)
# in place of my_query.sql. All of them are checked, or the one file you name, or the
# files with the same names in another folder you name.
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

answer=$(mktemp)
trap 'rm -f "$answer"' EXIT

# check_one <query.sql> <step>: the step is empty when the exercise has one query
check_one() {
  if ! duckdb -readonly -jsonlines "$db" < "$1" > "$answer"; then
    echo
    echo "DuckDB could not run your query. Its message is above. The ^ points at the place where it stopped."
    return 1
  fi
  if ! output=$({ echo "set variable answer_file = '$answer'; set variable step = '$2';"; cat "$check"; } | duckdb -readonly "$db" 2>&1); then
    echo "Your query runs, but I cannot read its result. Keep only the query in the file: no second query, and no lines that begin with a dot."
    echo "If that is so already, the fault is in the check and not in your query. DuckDB said:"
    grep -m 1 -i 'error' <<< "$output" || true
    return 1
  fi
  printf '%s\n' "$output"
  grep -q '^All right\.' <<< "$output"
}

# is_empty <query.sql>: nothing in it but comments and blank lines, or no such file
is_empty() { ! grep -qvE '^[[:space:]]*(--.*)?$' "$1" 2> /dev/null; }

if [ -f "$folder/my_query.sql" ]; then
  [ -f "$query" ] || { echo "no such file: $query" >&2; exit 2; }
  echo "Checking $query"
  echo
  if check_one "$query" ""; then exit 0; else exit 1; fi
fi

# A query for each step.
place=${3:-$folder}; place=${place%/}
[ -e "$place" ] || { echo "no such file: $place" >&2; exit 2; }
if [ -f "$place" ]; then
  if [ ! -f "$folder/$(basename "$place")" ]; then
    echo "I cannot tell which step $place is for. Give it the same name as the file in $folder." >&2
    exit 2
  fi
  echo "Checking $place"
  echo
  if is_empty "$place"; then echo "This file is still empty. Write your query in it, save it and check again."; exit 1; fi
  step=$(basename "$place")
  if check_one "$place" "${step%%-*}"; then exit 0; else exit 1; fi
fi
echo "Checking the queries in $place"
echo
last=""                             # the last file with a query in it: that one is shown in full
for f in "$folder"/[0-9]*.sql; do
  if ! is_empty "$place/$(basename "$f")"; then last=$(basename "$f"); fi
done
open=""
for f in "$folder"/[0-9]*.sql; do
  name=$(basename "$f")
  if is_empty "$place/$name"; then
    echo "$name: still empty."
    open="$open, $name"
  elif said=$(check_one "$place/$name" "${name%%-*}" 2>&1); then
    if [ "$name" = "$last" ]; then printf '%s\n%s\n\n' "$name" "$said"; else echo "$name: all right."; fi
  else
    printf '%s\n%s\n\n' "$name" "$said"
    open="$open, $name"
  fi
done
[ "$name" = "$last" ] || echo       # after a full one there is a blank line already
if [ -n "$open" ]; then
  echo "Not finished yet: ${open#, }."
  exit 1
fi
echo "All right. Every query is right."
