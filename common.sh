# shellcheck shell=bash
# Helpers shared by the install scripts. Source this file, do not execute it.

# require_cmds CMD... - exit with a clear message if any command is missing.
require_cmds() {
  local cmd
  local missing=()

  for cmd in "$@"; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
      missing+=("$cmd")
    fi
  done

  if [ "${#missing[@]}" -gt 0 ]; then
    echo "error: required command(s) not found in PATH: ${missing[*]}" >&2
    echo "Install them first; see the Prerequisites section of README.md." >&2
    exit 1
  fi
}

# report_leftover_job JOB - print the end of the log of an init job that an
# earlier run left behind. A job that succeeds is deleted by its hook
# policy, so one that still exists failed or never finished, and the helm
# run that follows deletes it, and its log with it, before creating a new
# one. Does nothing when there is no such job or no kubectl.
report_leftover_job() {
  local job=$1 log

  command -v kubectl >/dev/null 2>&1 || return 0
  kubectl get job "$job" >/dev/null 2>&1 || return 0

  echo "note: the job $job is left over from an earlier run that did not succeed:" >&2
  kubectl get job "$job" >&2 || true
  # A container that keeps failing is restarted in place; its last output
  # is then in the log of the previous attempt.
  # kubectl reports a previous log that is already gone on stdout, without
  # a line end; leave that message out.
  log=$(
    {
      kubectl logs "job/$job" --previous --tail=20 2>/dev/null || true
      kubectl logs "job/$job" --tail=20 2>/dev/null || true
    } | sed -E -e 's#unable to retrieve container logs for [a-z-]+://[0-9a-f]{64}##' -e '/^$/d'
  )
  if [ -n "$log" ]; then
    echo "--- last lines of its log ---" >&2
    echo "$log" >&2
  else
    echo "It has no log; \"kubectl describe job $job\" may tell why." >&2
  fi
  echo "--- end of the note; the job is replaced now ---" >&2
}
