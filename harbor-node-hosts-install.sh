#!/usr/bin/env bash
#
# Make harbor.local resolve on the cluster nodes. kind-config.yaml tells
# containerd how to pull from harbor.local, but the nodes cannot look that
# name up: without an entry in their /etc/hosts every pull of
# harbor.local/<project>/<image> fails with "lookup harbor.local ... i/o
# timeout". The entry points at the node that runs the ingress controller.
#
# A node loses the entry when its container is restarted (Docker writes
# /etc/hosts anew), for example after a reboot of the machine; run the
# script again then. It can be run any number of times.

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds docker kubectl

# The registry name the nodes pull from, as configured in kind-config.yaml.
HARBOR_HOST="${HARBOR_HOST:-harbor.local}"

# kind-config.yaml labels the node that has the ingress ports, and
# ingress-nginx-install.sh keeps the controller on it.
INGRESS_IP=$(kubectl get nodes -l ingress-ready=true \
  -o 'jsonpath={range .items[*]}{range .status.addresses[?(@.type=="InternalIP")]}{.address}{"\n"}{end}{end}' |
  head -n 1)
if [ -z "$INGRESS_IP" ]; then
  echo "error: no node with the label ingress-ready=true and an internal address was found" >&2
  exit 1
fi

# kind names the node containers after the nodes.
for node in $(kubectl get nodes -o 'jsonpath={.items[*].metadata.name}'); do
  echo "$node: $INGRESS_IP $HARBOR_HOST"
  # /etc/hosts is a file mounted into the container: it can be rewritten
  # but not replaced, which rules out "sed -i". An older entry for the name
  # is dropped first.
  docker exec -i "$node" sh -s -- "$INGRESS_IP" "$HARBOR_HOST" <<'EOT'
set -eu
kept=$(awk -v host="$2" '{ for (i = 2; i <= NF; i++) if ($i == host) next; print }' /etc/hosts)
printf '%s\n%s %s\n' "$kept" "$1" "$2" > /etc/hosts
EOT
done
