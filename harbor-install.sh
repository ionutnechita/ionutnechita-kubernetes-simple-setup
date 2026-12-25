#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds helm

set -x

helm repo add harbor https://helm.goharbor.io
helm repo update
helm install harbor harbor/harbor -f harbor/values.yaml --wait
