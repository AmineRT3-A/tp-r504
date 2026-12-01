#!/bin/bash
# Arrêt des 3 conteneurs (supprimés automatiquement grâce à --rm)
docker stop nginx-lb nginx1 nginx2

# Suppression du réseau
docker network rm tplb
