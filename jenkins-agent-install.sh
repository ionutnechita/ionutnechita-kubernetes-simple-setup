#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds helm

set -x

helm install jenkins-agent -f jenkins-agent-helm/custom-values.yaml jenkins-agent-helm --wait
