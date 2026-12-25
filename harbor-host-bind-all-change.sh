#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds kubectl

set -x

kubectl get ingress harbor-ingress -o yaml > harbor/harbor-ingress.yaml
sed -i 's/host: localhost/host:/' harbor/harbor-ingress.yaml
kubectl delete ingress harbor-ingress
kubectl apply -f harbor/harbor-ingress.yaml
