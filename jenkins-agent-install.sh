#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds helm kubectl

# How long to watch the agent after the install, in seconds; 0 skips the
# check. Refuse anything else before the install changes the cluster.
AGENT_CHECK_SECONDS="${AGENT_CHECK_SECONDS:-90}"
case "$AGENT_CHECK_SECONDS" in
  # More than nine digits would overflow the arithmetic further down.
  "" | *[!0-9]* | ??????????*)
    echo "error: AGENT_CHECK_SECONDS must be a whole number of seconds with at most nine digits (0 skips the check), got '${AGENT_CHECK_SECONDS}'" >&2
    exit 1
    ;;
esac
# A value such as 010 would be read as octal further down.
AGENT_CHECK_SECONDS=$((10#$AGENT_CHECK_SECONDS))

# The agent secret is specific to one Jenkins controller: copy it from the
# agent's page in Jenkins (Manage Jenkins > Nodes). Set JENKINS_AGENT_SECRET
# and/or JENKINS_AGENT_URL to override jenkins-agent-helm/custom-values.yaml
# without editing it.

# A line break inside a quoted YAML string is read as a space, so such a
# value would reach the agent changed; no secret or URL has one, or a tab.
for name in JENKINS_AGENT_SECRET JENKINS_AGENT_URL; do
  case "${!name:-}" in
    *[[:cntrl:]]*)
      echo "error: $name contains a line break or another control character" >&2
      exit 1
      ;;
  esac
done

# yaml_string VALUE - VALUE as a double-quoted YAML string.
yaml_string() {
  local value=$1
  value=${value//\\/\\\\}
  value=${value//\"/\\\"}
  printf '"%s"' "$value"
}

# agent_overrides - a values document with the settings taken from the
# environment.
agent_overrides() {
  if [ -z "${JENKINS_AGENT_SECRET:-}" ] && [ -z "${JENKINS_AGENT_URL:-}" ]; then
    echo "{}"
    return
  fi
  echo "agent:"
  if [ -n "${JENKINS_AGENT_SECRET:-}" ]; then
    echo "  secret: $(yaml_string "$JENKINS_AGENT_SECRET")"
  fi
  if [ -n "${JENKINS_AGENT_URL:-}" ]; then
    echo "  jenkinsUrl: $(yaml_string "$JENKINS_AGENT_URL")"
  fi
}

# The log of a failed init job would be lost with the job that helm
# deletes before it creates the new one.
report_leftover_job jenkins-agent-init-permissions

# "upgrade --install" makes the script safe to run again, for example with
# a new secret, and --reset-values makes every run start from the values of
# the chart plus custom-values.yaml, whatever an earlier upgrade set.
# Arguments of this script are passed on to helm, for example
# --set image.tag=...; do not pass the secret that way.
# The overrides reach helm on its standard input ("-f -") and
# not as --set arguments: a command line can be read by every user of the
# machine (ps) while helm runs, and the secret must not appear there.
# Tracing stays off so that it is not echoed either.
echo "+ helm upgrade --install jenkins-agent jenkins-agent-helm"
agent_overrides |
  helm upgrade --install jenkins-agent jenkins-agent-helm \
    --reset-values -f jenkins-agent-helm/custom-values.yaml -f - --wait "$@"

# The agent has no port or health file a probe could check, so the pod
# counts as ready the moment its container starts and --wait above succeeds
# even when the agent cannot work with Jenkins. Watch the pod for a while
# instead. The agent logs "Connected" once the controller has accepted it
# and "Terminated" when the connection is closed again. A refused secret or
# an unreachable URL makes it exit, so the container restarts; a controller
# that drops the agent after the handshake (for example over a Java version
# mismatch) makes it reconnect in a loop without ever restarting.
AGENT_SELECTOR="app=jenkins-agent"

if [ "$AGENT_CHECK_SECONDS" -eq 0 ]; then
  echo "AGENT_CHECK_SECONDS=0: not checking whether the agent connects to Jenkins"
  exit 0
fi

# agent_field JSONPATH - a field of the newest agent pod, empty if none.
agent_field() {
  kubectl get pods -l "$AGENT_SELECTOR" --sort-by=.metadata.creationTimestamp \
    -o "jsonpath={.items[-1:].$1}" 2>/dev/null || true
}

# agent_log POD [--previous] - the log without the stack frames of Java
# exceptions. kubectl reports a log that is already gone on stdout.
agent_log() {
  { kubectl logs "$@" 2>/dev/null || true; } |
    { grep -v -e '^[[:space:]]*at ' -e '^unable to retrieve container logs' || true; }
}

# agent_secret POD - the secret the pod's agent was started with, taken from
# the container arguments; empty if it cannot be read.
agent_secret() {
  { kubectl get pod "$1" \
    -o 'jsonpath={range .spec.containers[0].args[*]}{@}{"\n"}{end}' 2>/dev/null || true; } |
    awk 'previous == "-secret" { print; exit } { previous = $0 }'
}

# redact SECRET - copy stdin to stdout with every occurrence of SECRET
# replaced. The agent prints its options, the secret among them, when it
# rejects its command line. The secret is passed to awk in the environment,
# which unlike an argument other users cannot see.
redact() {
  REDACT="$1" awk '
    BEGIN { secret = ENVIRON["REDACT"] }
    {
      line = ""
      while (length(secret) > 0 && (at = index($0, secret)) > 0) {
        line = line substr($0, 1, at - 1) "<secret>"
        $0 = substr($0, at + length(secret))
      }
      print line $0
    }'
}

agent_failed() {
  local pod log secret
  pod=$(agent_field metadata.name)
  echo "error: $1" >&2
  if [ -z "$pod" ]; then
    # Without a pod name either there is no pod or kubectl cannot reach
    # the cluster; let kubectl say which.
    echo "No pod with the label $AGENT_SELECTOR was found:" >&2
    kubectl get pods -l "$AGENT_SELECTOR" >&2 || true
    exit 1
  fi
  kubectl get pod "$pod" >&2 || true
  # After a restart the reason may be in the log of the container that
  # exited before the current one.
  log=$(
    agent_log "$pod" --previous
    agent_log "$pod"
  )
  # The log may hold the secret, which has to be known to be blanked out.
  secret=$(agent_secret "$pod")
  if [ -z "$secret" ]; then
    secret=${JENKINS_AGENT_SECRET:-}
  fi
  if [ -n "$secret" ]; then
    echo "--- last lines of the agent log (pod $pod) ---" >&2
    tail -n 25 <<<"$log" | redact "$secret" >&2
  else
    echo "The agent log is not shown: the secret could not be read from the pod, so it" >&2
    echo "cannot be blanked out of the log. See \"kubectl logs $pod\"." >&2
  fi
  cat >&2 <<'EOT'
--- what to check ---
- "Response code was not 101: 400" or "... 403": no agent with this name
  exists in this Jenkins, or the secret is not the one of that agent.
  Create the agent in Jenkins (Manage Jenkins > Nodes) and pass its secret
  in JENKINS_AGENT_SECRET.
- "Connection failed", "UnresolvedAddressException", "Connection refused"
  or "404": the URL is wrong or Jenkins is not up. Check JENKINS_AGENT_URL,
  including the URL prefix.
- "UnsupportedClassVersionError" after "Connected": the Java in the agent
  image is older than this Jenkins accepts. Use an agent image with a newer
  Java (image.repository and image.tag of jenkins-agent-helm).
EOT
  exit 1
}

echo "Waiting up to ${AGENT_CHECK_SECONDS}s for the agent to connect to Jenkins"
deadline=$((SECONDS + AGENT_CHECK_SECONDS))
connected_checks=0
while :; do
  pod=$(agent_field metadata.name)
  restarts=$(agent_field 'status.containerStatuses[0].restartCount')
  if [ "${restarts:-0}" -gt 0 ]; then
    agent_failed "the agent container has restarted ${restarts} time(s)"
  fi

  # Whichever of the two messages came last tells the current state.
  state=""
  if [ -n "$pod" ]; then
    state=$(agent_log "$pod" |
      awk '/INFO: Connected/ { s = "connected" } /INFO: Terminated/ { s = "terminated" } END { print s }')
  fi
  case "$state" in
    connected)
      # Three checks in a row: the connection has held for ten seconds.
      connected_checks=$((connected_checks + 1))
      if [ "$connected_checks" -ge 3 ]; then
        echo "The agent is connected to Jenkins (pod $pod)."
        exit 0
      fi
      ;;
    terminated)
      agent_failed "Jenkins accepted the agent and then closed the connection"
      ;;
    *)
      connected_checks=0
      ;;
  esac

  # A connection that is being confirmed gets its remaining checks even
  # when the time is up.
  if [ "$state" != connected ] && [ "$SECONDS" -ge "$deadline" ]; then
    agent_failed "the agent did not connect to Jenkins within ${AGENT_CHECK_SECONDS}s"
  fi
  sleep 5
done
