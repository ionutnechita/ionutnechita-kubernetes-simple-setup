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
