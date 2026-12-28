#!/usr/bin/env bash
# Stores the Anthropic API key in AWS Secrets Manager without showing it on screen
# or saving it in shell history. Usage: bash scripts/set-anthropic-key.sh
set -euo pipefail
export AWS_REGION="${ROVA_REGION:-eu-central-1}"
read -r -s -p "Anthropic API açarını yapışdırın (ekranda görünməyəcək): " KEY
echo
case "$KEY" in
  sk-ant-*) ;;
  *) echo "Bu, Anthropic API açarına oxşamır (sk-ant- ilə başlamalıdır)." >&2; exit 1 ;;
esac
aws secretsmanager put-secret-value --secret-id rova/anthropic-api-key --secret-string "$KEY" >/dev/null
unset KEY
echo "Saxlandı. Rova söhbəti 5 dəqiqə ərzində işə düşəcək."
