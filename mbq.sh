#!/bin/bash
# Run arbitrary native SQL against DZ Metabase.
# Usage:
#   ./mbq.sh "SELECT 1"
#   ./mbq.sh -f query.sql
#   ./mbq.sh <<'SQL' ... SQL          (heredoc, multi-line)
#   ./mbq.sh -r "SELECT 1"            (raw full JSON instead of TSV)
# Overridable: MB_SESSION=... MB_DB=... MB_URL=... ./mbq.sh "..."
set -euo pipefail

MB_URL="${MB_URL:-https://digitalzone.metabaseapp.com}"
MB_DB="${MB_DB:-34}"                                    # 34 = ClickHouse warehouse, 3 = Postgres transactional
MB_SESSION="${MB_SESSION:-acd590a9-39fa-42ad-8c9f-0ef6b41ff479}"

RAW=0; SQL=""
while [ $# -gt 0 ]; do
  case "$1" in
    -r) RAW=1; shift ;;
    -f) SQL="$(cat "$2")"; shift 2 ;;
    *)  SQL="$1"; shift ;;
  esac
done
if [ -z "$SQL" ] && [ ! -t 0 ]; then SQL="$(cat)"; fi   # stdin / heredoc
if [ -z "$SQL" ]; then echo "no SQL provided" >&2; exit 1; fi

BODY="$(jq -n --arg q "$SQL" --argjson db "$MB_DB" \
  '{database:$db, type:"native", native:{query:$q, "template-tags":{}}, middleware:{"js-int-to-string?":true,"userland-query?":true,"add-default-userland-constraints?":true}}')"

RESP="$(curl -s -X POST "$MB_URL/api/dataset" \
  -H "Content-Type: application/json" \
  -H "X-Metabase-Session: $MB_SESSION" \
  -d "$BODY")"

[ "$RAW" = 1 ] && { echo "$RESP"; exit 0; }
echo "$RESP" | jq -e '.error // .errors' >/dev/null 2>&1 && { echo "$RESP" | jq '.error // .errors'; exit 1; }
echo "$RESP" | jq -r '(.data.cols | map(.display_name) | @tsv), (.data.rows[] | @tsv)'
