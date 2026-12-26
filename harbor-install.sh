#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds helm

# Harbor chart version to install (chart 1.20.0 ships Harbor 2.16.0);
# override from the environment.
HARBOR_CHART_VERSION="${HARBOR_CHART_VERSION:-1.20.0}"

set -x

helm repo add harbor https://helm.goharbor.io
helm repo update
# "upgrade --install" makes the script safe to run again. An upgrade
# restores the ingress host that harbor-host-bind-all-change.sh removes;
# run that script again afterwards.
helm upgrade --install harbor harbor/harbor --version "$HARBOR_CHART_VERSION" -f harbor/values.yaml --wait
