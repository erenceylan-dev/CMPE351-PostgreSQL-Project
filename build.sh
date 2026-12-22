#!/usr/bin/env bash
# Final build. Recreates only the project schema in the explicitly named database.
set -euo pipefail
cd -- "$(dirname -- "$0")"
if [[ $# -ne 1 || ! "$1" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ || "$1" == postgres || "$1" == template0 || "$1" == template1 ]]; then
  echo 'Usage: bash build.sh <dedicated_project_database>' >&2
  exit 2
fi
printf 'Building ticket schema in database %s\n' "$1"
"${PSQL:-psql}" -X -d "$1" -v ON_ERROR_STOP=1 \
  -f sql/00_reset.sql -f sql/01_schema.sql -f sql/02_functions.sql -f sql/04_views.sql -f sql/06_seed.sql -f sql/05_triggers.sql -f sql/03_procedures.sql -f sql/07_indexes.sql -f sql/08_security.sql
printf 'SUCCESS: Database build completed.\n'
