#!/usr/bin/env bash
set -euo pipefail
ip=$1
for intento in $(seq 1 60); do
  docker info >/dev/null 2>&1 && break
  sleep 5
done
if [[ $(docker info --format '{{.Swarm.LocalNodeState}}') == inactive ]]; then
  docker swarm init --advertise-addr "$ip" >/dev/null
fi
id=$(docker info --format '{{.Swarm.NodeID}}')
docker node update --label-add siniestro_datos=true --label-add siniestro_zona=manager "$id" >/dev/null
