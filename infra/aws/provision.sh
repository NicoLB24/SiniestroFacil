#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
: "${AWS_REGION:?Configura AWS_REGION}"
: "${AWS_ACCOUNT_ID:?Configura el ID esperado de la cuenta del laboratorio}"
: "${IMAGE_TAG:?Falta la etiqueta de la entrega}"
: "${DEMO_PASSWORD:?Falta la clave inicial de la demostracion}"
export AWS_PAGER=""
[[ "$DEMO_PASSWORD" =~ ^[A-Za-z0-9_-]{12,64}$ ]] || {
  echo "DEMO_PASSWORD debe tener 12-64 letras, numeros, guiones o guiones bajos"; exit 1;
}
stack="${STACK_NAME:-siniestrofacil-ev3}"
account=$(aws sts get-caller-identity --query Account --output text)
[[ "$account" == "$AWS_ACCOUNT_ID" ]] || { echo "La sesion no corresponde a la cuenta esperada"; exit 1; }
bucket="sf-ev3-$account-$AWS_REGION"
prefix="releases/$IMAGE_TAG"
parameter="/$stack/demo-password"
iam_role="${LAMBDA_ROLE_ARN:-arn:aws:iam::$account:role/LabRole}"
instance_profile="${INSTANCE_PROFILE:-LabInstanceProfile}"

if ! aws s3api head-bucket --bucket "$bucket" --expected-bucket-owner "$account" 2>/dev/null; then
  args=()
  if [[ "$AWS_REGION" != us-east-1 ]]; then
    args+=(--create-bucket-configuration "LocationConstraint=$AWS_REGION")
  fi
  aws s3api create-bucket --bucket "$bucket" "${args[@]}" >/dev/null
fi
aws s3api put-public-access-block --bucket "$bucket" --expected-bucket-owner "$account" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

if ! aws ssm get-parameter --name "$parameter" >/dev/null 2>&1; then
  aws ssm put-parameter --name "$parameter" --type SecureString --value "$DEMO_PASSWORD" >/dev/null
fi

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
python3 -m zipfile -c "$tmp/handler.zip" serverless/handler.py
tar -czf "$tmp/swarm.tgz" -C infra/swarm .
aws s3 cp "$tmp/handler.zip" "s3://$bucket/$prefix/handler.zip" --sse AES256
aws s3 cp "$tmp/swarm.tgz" "s3://$bucket/$prefix/swarm.tgz" --sse AES256

vpc="${VPC_ID:-$(aws ec2 describe-vpcs --filters Name=is-default,Values=true --query 'Vpcs[0].VpcId' --output text)}"
[[ "$vpc" == vpc-* ]] || { echo "Indica VPC_ID con una VPC del laboratorio"; exit 1; }
subnets="${SUBNET_IDS:-}"
if [[ -z "$subnets" ]]; then
  subnets=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$vpc" \
    Name=default-for-az,Values=true --query 'sort_by(Subnets,&AvailabilityZone)[0:2].SubnetId' \
    --output text | tr '\t' ',')
fi
[[ "$subnets" == subnet-*,subnet-* ]] || { echo "Se requieren dos subredes publicas en zonas distintas"; exit 1; }
ami="${AMI_ID:-$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)}"
aws cloudformation validate-template --template-body file://infra/aws/template.yml >/dev/null
aws cloudformation deploy --template-file infra/aws/template.yml --stack-name "$stack" \
  --no-fail-on-empty-changeset --parameter-overrides \
  "VpcId=$vpc" "Subnets=$subnets" "Ami=$ami" "InstanceType=${INSTANCE_TYPE:-t3.medium}" \
  "InstanceProfile=$instance_profile" "LambdaRoleArn=$iam_role" \
  "ArtifactBucket=$bucket" "ArtifactKey=$prefix/handler.zip"

if [[ -n "${GITHUB_ENV:-}" ]]; then
  echo "SF_BUCKET=$bucket" >> "$GITHUB_ENV"
fi
