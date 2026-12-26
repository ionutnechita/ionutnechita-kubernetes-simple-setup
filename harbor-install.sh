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
# "upgrade --install" makes the script safe to run again, and
# --reset-values makes every run start from the values of the chart plus
# harbor/values.yaml, whatever an earlier upgrade set. Arguments of this
# script are passed on to helm, for example --set or -f. An upgrade
# restores the ingress host that harbor-host-bind-all-change.sh removes;
# run that script again afterwards.
helm upgrade --install harbor harbor/harbor --version "$HARBOR_CHART_VERSION" --reset-values -f harbor/values.yaml --wait "$@"
