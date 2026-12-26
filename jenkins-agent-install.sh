#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds helm

# The agent secret is specific to one Jenkins controller: copy it from the
# agent's page in Jenkins (Manage Jenkins > Nodes). Set JENKINS_AGENT_SECRET
# and/or JENKINS_AGENT_URL to override jenkins-agent-helm/custom-values.yaml
# without editing it. Tracing stays off here so the secret is not echoed.
EXTRA_ARGS=()
if [ -n "${JENKINS_AGENT_SECRET:-}" ]; then
  EXTRA_ARGS+=(--set-string "agent.secret=${JENKINS_AGENT_SECRET}")
fi
if [ -n "${JENKINS_AGENT_URL:-}" ]; then
  EXTRA_ARGS+=(--set-string "agent.jenkinsUrl=${JENKINS_AGENT_URL}")
fi

# "upgrade --install" makes the script safe to run again, for example with
# a new secret.
echo "+ helm upgrade --install jenkins-agent jenkins-agent-helm"
helm upgrade --install jenkins-agent jenkins-agent-helm -f jenkins-agent-helm/custom-values.yaml --wait ${EXTRA_ARGS[@]+"${EXTRA_ARGS[@]}"}
