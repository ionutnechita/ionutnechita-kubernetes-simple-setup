#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds helm

# The log of a failed init job would be lost with the job that helm
# deletes before it creates the new one.
report_leftover_job jenkins-init-permissions

set -x

# "upgrade --install" installs the release or, when it already exists,
# brings it in line with the chart, so the script can be run again.
# --reset-values makes every run start from the values of the chart: without
# it an upgrade that is given no values keeps those of the previous
# release, including a --set from an earlier manual upgrade. Arguments of
# this script are passed on to helm, for example --set controller.prefix=/ci.
# The timeout covers the image pull plus the 5 minutes the startup probe
# gives Jenkins for its first boot.
helm upgrade --install jenkins jenkins-helm --reset-values --wait --timeout 10m "$@"
