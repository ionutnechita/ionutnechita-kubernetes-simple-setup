#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds kubectl

set -x

# The chart only renders the ingress for a fixed host name ("localhost" in
# harbor/values.yaml). Drop the host from the rule so Harbor answers on
# every name and address that reaches the ingress controller.
if [ -n "$(kubectl get ingress harbor-ingress -o jsonpath='{.spec.rules[0].host}')" ]; then
  kubectl patch ingress harbor-ingress --type=json \
    -p '[{"op": "remove", "path": "/spec/rules/0/host"}]'
fi
