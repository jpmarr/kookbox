#!/usr/bin/env bash
# Builds and deploys the name service stack, then sets the zone's SOA TTL and
# negative-caching minimum to 60 s. Uses the ambient AWS credentials.
set -euo pipefail

cd "$(dirname "$0")"
export AWS_REGION=us-east-1
STACK=kookbox-namesvc
ZONE_ID=Z06084532GN0QWTR6UUT4
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
BUCKET=kookbox-namesvc-code-$ACCOUNT

build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -trimpath -tags lambda.norpc -ldflags=-s -o "$build/bootstrap" .
touch -t 202001010000 "$build/bootstrap"
(cd "$build" && zip -qX namesvc.zip bootstrap)
KEY=namesvc-$(shasum -a 256 "$build/namesvc.zip" | cut -c1-16).zip

if ! aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
  aws s3api create-bucket --bucket "$BUCKET" >/dev/null
  aws s3api put-public-access-block --bucket "$BUCKET" \
    --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
fi
aws s3 cp --quiet "$build/namesvc.zip" "s3://$BUCKET/$KEY"

aws cloudformation deploy --stack-name "$STACK" --template-file template.yaml \
  --capabilities CAPABILITY_NAMED_IAM --no-fail-on-empty-changeset \
  --parameter-overrides CodeBucket="$BUCKET" CodeKey="$KEY" \
  --tags app=kookbox-namesvc

soa=$(aws route53 list-resource-record-sets --hosted-zone-id "$ZONE_ID" \
  --query "ResourceRecordSets[?Type=='SOA'] | [0]" --output json)
want=$(jq -c '.TTL = 60 | .ResourceRecords[0].Value |= (split(" ") | .[6] = "60" | join(" "))' <<<"$soa")
if [ "$(jq -c . <<<"$soa")" != "$want" ]; then
  aws route53 change-resource-record-sets --hosted-zone-id "$ZONE_ID" \
    --change-batch "{\"Changes\":[{\"Action\":\"UPSERT\",\"ResourceRecordSet\":$want}]}" >/dev/null
  echo "zone SOA set to TTL 60, minimum 60"
fi

aws cloudformation describe-stacks --stack-name "$STACK" --query 'Stacks[0].Outputs' --output table
