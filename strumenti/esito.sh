#!/usr/bin/env bash
# Mostra errori e avvisi dell'ultimo controllo su GitHub (o di quello indicato).
cd "$(dirname "$0")/.."; ID=${1:-$(gh run list --workflow controllo.yml --limit 1 --json databaseId --jq '.[0].databaseId')}
gh run view "$ID" --log 2>/dev/null | sed 's/^[^\t]*\t[^\t]*\t[0-9TZ:.-]* //' | grep -E "^app.*(error|warning):" | sort -u | cut -c1-360 | head -"${2:-90}"
