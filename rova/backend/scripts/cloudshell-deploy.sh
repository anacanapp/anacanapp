#!/usr/bin/env bash
# Deploys the Rova backend from AWS CloudShell (or any shell with AWS credentials).
# Usage: bash scripts/cloudshell-deploy.sh
set -euo pipefail
cd "$(dirname "$0")/.."

export ROVA_REGION="${ROVA_REGION:-eu-central-1}"
export AWS_REGION="$ROVA_REGION" CDK_DEFAULT_REGION="$ROVA_REGION"

node_major=$(node -p 'process.versions.node.split(".")[0]')
if [ "$node_major" -lt 20 ]; then
  echo "Node 20 və ya daha yenisi lazımdır (indi: $(node -v))." >&2
  exit 1
fi

ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
export CDK_DEFAULT_ACCOUNT="$ACCOUNT"
echo "AWS hesabı: $ACCOUNT · region: $ROVA_REGION"

npm ci --no-audit --no-fund
npm test
npx cdk bootstrap "aws://$ACCOUNT/$ROVA_REGION"
npx cdk deploy --require-approval never --outputs-file outputs.json

echo
echo "=== Rova backend hazırdır. Aşağıdakı sətirləri Claude-a göndərin (gizli məlumat deyil): ==="
node -e 'const o=require("./outputs.json").RovaStack;for(const k of Object.keys(o).sort())console.log(k+": "+o[k])'
