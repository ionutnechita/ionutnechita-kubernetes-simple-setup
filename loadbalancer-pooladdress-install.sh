#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=common.sh
. ./common.sh

require_cmds docker kubectl

set -x

# First IPv4 subnet of the "kind" Docker network, e.g. 172.18.0.0/16.
SUBNET=$(docker network inspect -f '{{range .IPAM.Config}}{{println .Subnet}}{{end}}' kind |
  grep -E -m1 '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$' || true)

if [ -z "$SUBNET" ]; then
  echo "error: no IPv4 subnet found on the 'kind' Docker network" >&2
  exit 1
fi

# The pool is carved out of the top of the subnet and assumes a /16,
# which is what kind creates by default.
NETWORK_PREFIX=$(echo "$SUBNET" | cut -d. -f1,2)

cat <<EOF >metallb-config.yaml
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: example
  namespace: metallb-system
spec:
  addresses:
  - ${NETWORK_PREFIX}.255.200-${NETWORK_PREFIX}.255.250
---
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: empty
  namespace: metallb-system
EOF

kubectl apply -f metallb-config.yaml
