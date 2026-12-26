#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds helm

set -x

# "upgrade --install" installs the release or, when it already exists,
# brings it in line with the chart, so the script can be run again. The
# timeout covers the image pull plus the 5 minutes the startup probe gives
# Jenkins for its first boot.
helm upgrade --install jenkins jenkins-helm --wait --timeout 10m
