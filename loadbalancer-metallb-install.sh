#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds kubectl

set -x

kubectl apply -f https://raw.githubusercontent.com/metallb/metallb/main/config/manifests/metallb-native.yaml --wait

PODS_NR=$(kubectl get pods -l app=metallb -n metallb-system | grep -c Running || true)

while [ "$PODS_NR" -ne 3 ]
do
 sleep 15
 PODS_NR=$(kubectl get pods -l app=metallb -n metallb-system | grep -c Running || true)
done
