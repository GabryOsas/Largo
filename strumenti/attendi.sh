#!/usr/bin/env bash
# Aspetta al massimo un minuto e mezzo che in una compilazione finiscano almeno N gruppi di prove: attendi.sh <id> <N>
for i in $(seq 1 9); do
  s=$(gh run view "$1" --json jobs -q '.jobs[]|select(.name|startswith("prove"))|.name[7:32]+" "+.status+" "+(.conclusion//"")')
  [ "$(grep -cE "completed (success|failure)" <<<"$s")" -ge "$2" ] && break; sleep 9
done; date +%H:%M; echo "$s"
