#!/usr/bin/env bash
set -euo pipefail
for intento in $(seq 1 60); do
  docker info >/dev/null 2>&1 && break
  sleep 5
done
if [[ $(docker info --format '{{.Swarm.LocalNodeState}}') == inactive ]]; then
  docker swarm join --token "$1" "$2:2377" >/dev/null
fi
docker info --format '{{.Swarm.NodeID}}'
