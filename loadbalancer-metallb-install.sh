#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds kubectl

# Released MetalLB tag to install; override from the environment.
METALLB_VERSION="${METALLB_VERSION:-v0.16.2}"

set -x

kubectl apply -f "https://raw.githubusercontent.com/metallb/metallb/${METALLB_VERSION}/config/manifests/metallb-native.yaml" --wait

PODS_NR=$(kubectl get pods -l app=metallb -n metallb-system | grep -c Running || true)

while [ "$PODS_NR" -ne 3 ]
do
 sleep 15
 PODS_NR=$(kubectl get pods -l app=metallb -n metallb-system | grep -c Running || true)
done
