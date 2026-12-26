#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds helm

# metrics-server chart version to install (chart 3.14.0 ships
# metrics-server 0.9.0); override from the environment.
METRICS_SERVER_CHART_VERSION="${METRICS_SERVER_CHART_VERSION:-3.14.0}"

set -x

helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server
helm repo update
# "upgrade --install" makes the script safe to run again, and
# --reset-values makes every run start from the values of the chart,
# whatever an earlier upgrade set. Arguments of this script are passed on
# to helm, for example --set or -f.
helm upgrade --install metrics-server metrics-server/metrics-server --version "$METRICS_SERVER_CHART_VERSION" --reset-values --set args="{--kubelet-insecure-tls}" -n kube-system "$@"
