#!/usr/bin/env bash
#
# Check that every tool used by the install scripts is available.

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds docker kind kubectl helm

echo "All prerequisites found: docker kind kubectl helm"
