#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds kubectl

# Released ingress-nginx tag to install; override from the environment.
INGRESS_NGINX_VERSION="${INGRESS_NGINX_VERSION:-controller-v1.15.1}"

# How long to wait for the ingress controller to become ready.
ROLLOUT_TIMEOUT="${ROLLOUT_TIMEOUT:-300s}"

set -x

kubectl apply -f "https://raw.githubusercontent.com/kubernetes/ingress-nginx/${INGRESS_NGINX_VERSION}/deploy/static/provider/kind/deploy.yaml"

# Since controller-v1.13.0 the kind manifest no longer pins the controller to
# the node labelled ingress-ready=true. kind-config.yaml forwards host ports
# 80 and 443 only to that node (the control plane), so keep the controller
# there; on the worker it would not be reachable through localhost.
kubectl patch deployment ingress-nginx-controller -n ingress-nginx --type=merge \
  -p '{"spec":{"template":{"spec":{"nodeSelector":{"ingress-ready":"true"}}}}}'

# Later installs create Ingress objects, which the controller's admission
# webhook rejects until the controller is up.
kubectl rollout status deployment/ingress-nginx-controller -n ingress-nginx --timeout="$ROLLOUT_TIMEOUT"
