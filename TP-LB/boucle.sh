#!/bin/bash
# 500 appels au load balancer sur le port 83
for i in $(seq 1 500); do
    curl -s http://localhost:83
done
