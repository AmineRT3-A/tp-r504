#!/bin/bash
# Compte les réponses de chaque serveur sur 500 requêtes
bash "$(dirname "$0")/boucle.sh" | sort | uniq -c

