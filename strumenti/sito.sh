#!/bin/bash
# Pubblica la cartella sito/ su https://gabryosas.github.io/Largo/: bash strumenti/sito.sh
# GitHub Pages legge il ramo gh-pages, che contiene solo quella cartella com'è nell'ultimo commit.
set -e; cd "$(git rev-parse --show-toplevel)"
albero=$(git rev-parse HEAD:sito); git fetch -q origin gh-pages 2>/dev/null && padre="-p $(git rev-parse FETCH_HEAD)" || padre=""
git push origin "$(git commit-tree "$albero" $padre -m "Sito: $(git log -1 --format=%h)"):refs/heads/gh-pages"
