#!/usr/bin/env bash
# Envia una orden a un nodo administrado y espera el resultado sin imprimirlo inicialmente.
ssm_run() {
  local instance="$1" cmd="$2" timeout="${3:-300}" id status poll
  id=$(aws ssm send-command --document-name AWS-RunShellScript --instance-ids "$instance" \
    --parameters "$(jq -nc --arg cmd "$cmd" --arg seconds "$timeout" \
      '{commands:[$cmd],executionTimeout:[$seconds]}')" \
    --query Command.CommandId --output text) || return 1
  for ((poll=0; poll<timeout/5+20; poll++)); do
    status=$(aws ssm get-command-invocation --command-id "$id" --instance-id "$instance" \
      --query Status --output text 2>/dev/null) || status=Pending
    case "$status" in
      Success)
        aws ssm get-command-invocation --command-id "$id" --instance-id "$instance" \
          --query StandardOutputContent --output text
        return ;;
      Failed|Cancelled|TimedOut|Cancelling)
        aws ssm get-command-invocation --command-id "$id" --instance-id "$instance" \
          --query StandardErrorContent --output text >&2
        return 1 ;;
    esac
    sleep 5
  done
  echo "Timeout SSM en $instance" >&2
  return 1
}

valor_stack() {
  aws cloudformation describe-stacks --stack-name "${STACK_NAME:-siniestrofacil-ev3}" \
    --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue | [0]" --output text
}
