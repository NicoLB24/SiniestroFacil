#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source infra/aws/ssm.sh
: "${AWS_REGION:?Falta AWS_REGION}"
: "${IMAGE_TAG:?Falta IMAGE_TAG}"
stack="${STACK_NAME:-siniestrofacil-ev3}"
account=$(aws sts get-caller-identity --query Account --output text)
bucket="${SF_BUCKET:-sf-ev3-$account-$AWS_REGION}"
manager=$(valor_stack ManagerId)
manager_ip=$(valor_stack ManagerIp)
worker=$(valor_stack WorkerId)
gateway=$(valor_stack GatewayUrl)
registry=$(valor_stack Registry)
queue=$(valor_stack QueueUrl)
prefix="s3://$bucket/releases/$IMAGE_TAG/swarm.tgz"
carpeta="/opt/siniestrofacil/$IMAGE_TAG"

for nodo in "$manager" "$worker"; do
  for intento in $(seq 1 48); do
    estado=$(aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$nodo" \
      --query 'InstanceInformationList[0].PingStatus' --output text)
    [[ "$estado" == Online ]] && break
    sleep 5
  done
  [[ "$estado" == Online ]] || { echo "SSM no registro el nodo $nodo"; exit 1; }
  ssm_run "$nodo" "set -eu; mkdir -p '$carpeta'; aws s3 cp '$prefix' '$carpeta/swarm.tgz' --region '$AWS_REGION'; tar -xzf '$carpeta/swarm.tgz' -C '$carpeta'" >/dev/null
done
ssm_run "$manager" "bash '$carpeta/manager.sh' '$manager_ip'" >/dev/null
token=$(ssm_run "$manager" 'docker swarm join-token -q worker' | tr -d '\r\n')
[[ "$token" == SWMTKN-* ]] || { echo "No se pudo obtener el token del worker"; exit 1; }
trap 'ssm_run "$manager" "docker swarm join-token --rotate -q worker >/dev/null" >/dev/null || true' EXIT
worker_id=$(ssm_run "$worker" "bash '$carpeta/worker.sh' '$token' '$manager_ip'" | tr -d '\r\n')
[[ "$worker_id" =~ ^[a-z0-9]+$ ]] || { echo "Identificador de nodo no valido"; exit 1; }
unset token
ssm_run "$manager" "docker swarm join-token --rotate -q worker >/dev/null" >/dev/null
trap - EXIT
ssm_run "$manager" "docker node update --label-add siniestro_zona=worker '$worker_id' >/dev/null"
ssm_run "$manager" "bash '$carpeta/deploy.sh' '$AWS_REGION' '$registry' '$IMAGE_TAG' '$queue' '/$stack/demo-password'" 780
curl --fail --silent --show-error --retry 20 --retry-all-errors --retry-delay 5 "$gateway/health"
echo
echo "API Gateway: $gateway"
if [[ -n "${GITHUB_ENV:-}" ]]; then
  echo "GATEWAY_URL=$gateway" >> "$GITHUB_ENV"
fi
