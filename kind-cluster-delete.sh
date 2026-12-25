#!/usr/bin/env bash
#
# Delete the cluster created by kind-cluster-create.sh. The data under
# /localdisk on the host is kept.

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds kind

set -x

kind delete cluster
