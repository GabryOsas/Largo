#!/usr/bin/env bash
# Prove del nucleo con solo le righe che servono.
cd "$(dirname "$0")/.." && mkdir -p nucleo/.build && cmd //c "nucleo\\prova.cmd $1" > nucleo/.build/prove.txt 2>&1
grep -E "error:|✘|×|recorded an issue|foto confrontate|proposte |netta |Test run with|Fatal|Expectation" nucleo/.build/prove.txt | cut -c1-300 | sort -u | head -${2:-50}
