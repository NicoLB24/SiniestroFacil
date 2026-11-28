#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source infra/aws/ssm.sh
manager=$(valor_stack ManagerId)
gateway=$(valor_stack GatewayUrl)
servicio="${1:-ms-denuncias}"
replicas="${2:-2}"
case "$servicio" in
  ms-auth-usuarios|ms-polizas|ms-denuncias|ms-talleres) ;;
  *) echo "Elige el nombre de uno de los cuatro microservicios"; exit 1 ;;
esac
[[ "$replicas" =~ ^[1-4]$ ]] || { echo "Elige entre una y cuatro replicas"; exit 1; }
python3 scripts/prueba-e2e.py --gateway "$gateway" --solo-carga &
prueba=$!
ssm_run "$manager" "docker service scale --detach=false sf_$servicio=$replicas && docker service ps sf_$servicio && docker stack services sf"
wait "$prueba"
