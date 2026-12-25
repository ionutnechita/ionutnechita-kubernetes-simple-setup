#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds kubectl

# Released MetalLB tag to install; override from the environment.
METALLB_VERSION="${METALLB_VERSION:-v0.16.2}"

# How long to wait for the MetalLB workloads to become ready.
ROLLOUT_TIMEOUT="${ROLLOUT_TIMEOUT:-300s}"

set -x

kubectl apply -f "https://raw.githubusercontent.com/metallb/metallb/${METALLB_VERSION}/config/manifests/metallb-native.yaml"

# The manifest creates the controller Deployment and the speaker DaemonSet.
kubectl rollout status deployment/controller -n metallb-system --timeout="$ROLLOUT_TIMEOUT"
kubectl rollout status daemonset/speaker -n metallb-system --timeout="$ROLLOUT_TIMEOUT"
