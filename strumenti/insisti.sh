#!/bin/bash
# Uso: bash strumenti/insisti.sh <run> [<run>…]
# GitHub annulla un lavoro se in 15 minuti non trova un Mac libero: qui si rilancia, al massimo 8 volte.
# Si ferma appena una prova fallisce davvero, perché quella va guardata.
R=GabryOsas/Largo
for r in "$@"; do (
  for giro in 1 2 3 4 5 6 7 8 9; do
    until [ "$(gh run view "$r" -R $R --json status --jq .status 2>/dev/null)" = completed ]; do sleep 40; done
    read -r annullati falliti < <(gh run view "$r" -R $R --json jobs --jq '[([.jobs[]|select(.conclusion=="cancelled")]|length), ([.jobs[]|select(.conclusion=="failure")]|length)]|join(" ")')
    [ "$annullati" = 0 ] || [ "$falliti" != 0 ] || [ $giro = 9 ] && break
    gh run rerun "$r" -R $R --failed >/dev/null 2>&1; sleep 60
  done
  echo "$r: giri $giro, annullati $annullati, falliti $falliti"
) & done; wait
