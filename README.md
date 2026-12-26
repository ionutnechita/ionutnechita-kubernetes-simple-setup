# kubernetes-simple-setup

Shell scripts and Helm charts that stand up a small local Kubernetes
environment on one machine with [kind](https://kind.sigs.k8s.io/): a two-node
cluster with an ingress controller, a load balancer, Jenkins with one agent,
a Harbor registry and metrics-server.

This is a development sandbox. It uses fixed default passwords, plain HTTP
and a privileged Docker socket mount. Do not expose it to a network you do
not trust.

## What gets installed

| Component | Source | Version | Namespace |
|-----------|--------|---------|-----------|
| kind cluster (1 control plane, 1 worker) | `kind-config.yaml` | node image of the installed kind | - |
| ingress-nginx | upstream kind manifest | `controller-v1.15.1` | `ingress-nginx` |
| MetalLB | upstream native manifest | `v0.16.2` | `metallb-system` |
| metrics-server | `metrics-server/metrics-server` chart | chart `3.14.0` (app 0.9.0) | `kube-system` |
| Jenkins controller | local chart `jenkins-helm` | image `jenkins/jenkins:2.580.3-lts` | `default` |
| Harbor | `harbor/harbor` chart | chart `1.20.0` (Harbor 2.16.0) | `default` |
| Jenkins agent | local chart `jenkins-agent-helm` | image `ionutnechitaintel/inbound-agent:bookworm-plus` | `default` |

The versions are pinned in the scripts and chart values. The script
variables (`INGRESS_NGINX_VERSION`, `METALLB_VERSION`,
`METRICS_SERVER_CHART_VERSION`, `HARBOR_CHART_VERSION`) can be overridden
from the environment, for example:

```sh
HARBOR_CHART_VERSION=1.19.5 ./harbor-install.sh
```

## Prerequisites

- Linux host with Docker (kind runs the nodes as Docker containers, and
  `loadbalancer-pooladdress-install.sh` calls `docker network inspect`)
- [kind](https://kind.sigs.k8s.io/docs/user/quick-start/#installation)
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- [helm](https://helm.sh/docs/intro/install/) (the charts lint and render
  with Helm 3.22 and Helm 4.3)
- Permission to create `/localdisk` on the host (usually root)
- Host ports 80, 443, 8080, 5000 and 50000 free
- A hosts entry so that `harbor.local` resolves to the machine, for example
  `127.0.0.1 harbor.local` in `/etc/hosts`

`./check-prerequisites.sh` verifies that `docker`, `kind`, `kubectl` and
`helm` are on `PATH`. Every script also checks the tools it needs itself and
stops with a message when one is missing.

On NixOS: install `kubectl`, `k9s`, `kind` and `helm`, and set
`networking.firewall.enable = false;` (or open the ports listed above).

## Installation

Run the scripts in this order. Each one stops at the first failing command.
Apart from `kind-cluster-create.sh`, a script can be run again: the Helm
based ones use `helm upgrade --install`, which installs a release or updates
the existing one in place, and the others use `kubectl apply`.

The Helm based scripts (`metric-server-install.sh`, `jenkins-install.sh`,
`harbor-install.sh`, `jenkins-agent-install.sh`) pass `--reset-values`, so
every run ends with the configuration described here: the chart's values
plus the values file or settings of the script. A value changed by hand
with `helm upgrade --set ...` is therefore gone after the next run of the
script. To keep an override, give it to the script, which passes its
arguments on to `helm upgrade`, and give it again on every run:

```sh
./jenkins-install.sh --set controller.prefix=/ci
./harbor-install.sh -f my-harbor-values.yaml
```

```sh
./check-prerequisites.sh
sudo ./path-install.sh
./kind-cluster-create.sh
./ingress-nginx-install.sh
./loadbalancer-metallb-install.sh
./loadbalancer-pooladdress-install.sh
./metric-server-install.sh
./jenkins-install.sh
./harbor-install.sh
./harbor-host-bind-all-change.sh
./harbor-node-hosts-install.sh
./jenkins-agent-install.sh        # needs an agent secret, see below
```

| Script | What it does |
|--------|--------------|
| `check-prerequisites.sh` | Checks that docker, kind, kubectl and helm are installed. |
| `path-install.sh` | Creates `/localdisk/external` and `/localdisk/external-worker` on the host. |
| `kind-cluster-create.sh` | Creates the cluster described in `kind-config.yaml`. |
| `ingress-nginx-install.sh` | Applies the ingress-nginx manifest for kind, pins the controller to the control-plane node (the one with host ports 80 and 443) and waits for it. |
| `loadbalancer-metallb-install.sh` | Applies the MetalLB manifest and waits for the controller and speakers. |
| `loadbalancer-pooladdress-install.sh` | Reads the IPv4 subnet of the `kind` Docker network, writes `metallb-config.yaml` with the pool `<a>.<b>.255.200-<a>.<b>.255.250` plus an L2 advertisement, and applies it. Assumes a /16 subnet. |
| `metric-server-install.sh` | Installs or upgrades metrics-server with `--kubelet-insecure-tls` (kind kubelets use self-signed certificates). |
| `jenkins-install.sh` | Installs or upgrades the `jenkins-helm` chart as release `jenkins` and waits until Jenkins answers on its login page (up to 10 minutes). |
| `harbor-install.sh` | Installs or upgrades Harbor with `harbor/values.yaml`. |
| `harbor-host-bind-all-change.sh` | Removes the `localhost` host from the Harbor ingress rule so Harbor answers on any host name. A later `helm upgrade` of Harbor puts the host back; run the script again. |
| `harbor-node-hosts-install.sh` | Adds `harbor.local` to `/etc/hosts` on every node, pointing at the node with the ingress controller, so that the nodes can pull images from Harbor (see [Pushing and pulling images](#pushing-and-pulling-images)). Run it again after the node containers were restarted. |
| `jenkins-agent-install.sh` | Installs or upgrades the `jenkins-agent-helm` chart as release `jenkins-agent`, then watches the agent pod for up to 90 seconds (`AGENT_CHECK_SECONDS`; `0` skips the check) and fails with the end of the agent log when the agent does not stay connected to Jenkins. Run it again to change the secret or URL. |
| `kind-cluster-delete.sh` | Deletes the cluster. |

`loadbalancer-pooladdress-install.sh` rewrites the tracked
`metallb-config.yaml`; the committed copy holds the range for the usual
`172.18.0.0/16` kind network.

### Connecting the Jenkins agent

The agent secret belongs to one Jenkins controller, so the value committed
in `jenkins-agent-helm/custom-values.yaml` only works with the Jenkins home
it was created in. For a fresh Jenkins:

1. Open Jenkins, go to *Manage Jenkins > Nodes* and create a permanent agent
   named `jenkins-agent` with remote root `/home/jenkins/agent`.
2. Copy the secret shown on the agent's page.
3. Install the agent with the secret, and optionally the controller URL:

   ```sh
   JENKINS_AGENT_SECRET=<secret> \
   JENKINS_AGENT_URL=http://jenkins-jenkins.default.svc.cluster.local/jenkins/ \
   ./jenkins-agent-install.sh
   ```

The script hands both values to Helm on its standard input, so the secret
does not show up in the process list. Without these variables the values
from `custom-values.yaml` are used. The
URL there is the in-cluster Service of the `jenkins` release in the `default`
namespace, which is what `jenkins-install.sh` creates.

The agent pod has no probe: the inbound agent offers no port or health file
to check, so Kubernetes reports the pod as ready as soon as the container
has started, also while the agent restarts over a refused secret. The
script therefore reads the pod's restart count and log after the install.
It succeeds once the agent has logged `Connected` and kept the connection
for ten seconds, and otherwise prints the last log lines and what to check.

### Pushing and pulling images

Harbor is reached through the ingress controller on port 80 of the machine,
over plain HTTP. From the machine itself the registry name `localhost`
needs no configuration, because Docker accepts plain HTTP from `localhost`:

```sh
docker login localhost                      # admin and the password under Access
docker tag busybox:1.37 localhost/library/busybox:1.37
docker push localhost/library/busybox:1.37
docker pull localhost/library/busybox:1.37
```

To use the name `harbor.local` with Docker instead, the hosts entry from the
prerequisites and `"insecure-registries": ["harbor.local"]` in
`/etc/docker/daemon.json` are needed, and `harbor-host-bind-all-change.sh`
must have been run.

Inside the cluster the same image is `harbor.local/library/busybox:1.37`.
`kind-config.yaml` gives containerd on the nodes the plain-HTTP endpoint and
the admin credentials for that name, so private projects can be pulled
without an image pull secret, but the nodes cannot resolve the name by
themselves. Two scripts make it work:

- `harbor-host-bind-all-change.sh` lets Harbor answer to `harbor.local`, and
- `harbor-node-hosts-install.sh` adds the name to `/etc/hosts` on the nodes.

Without the second one a pod with such an image stays in `ImagePullBackOff`
with `lookup harbor.local ... i/o timeout`.

## Access

| Service | URL | Default credentials |
|---------|-----|---------------------|
| Jenkins | `http://localhost/jenkins` | see below |
| Harbor | `http://harbor.local` (after `harbor-host-bind-all-change.sh`) or `http://localhost` | `admin` / `Harbor12345` |

All credentials here are defaults for a local-only installation; change
them before using the environment for anything else.

- Harbor: `Harbor12345` is Harbor's well-known default admin password. It
  is set in `harbor/values.yaml` and repeated in `kind-config.yaml`, where
  it lets containerd on the nodes pull from `harbor.local`.
- Jenkins: `jenkins-helm/values.yaml` defines `admin` / `jenkins123` and
  passes them to the container as `JENKINS_USER` and `JENKINS_PASS`. The
  stock `jenkins/jenkins` image does not read these variables, so a fresh
  Jenkins home still starts with the setup wizard; get the initial password
  with:

  ```sh
  kubectl exec deploy/jenkins-jenkins -- cat /var/jenkins_home/secrets/initialAdminPassword
  ```

## Host paths and ports

Host paths:

| Host path | Mounted in | Used for |
|-----------|------------|----------|
| `/localdisk/external` | control-plane node at `/external` | hostPath volumes of pods on the control plane; unused by default, because ordinary pods are scheduled on the worker |
| `/localdisk/external-worker` | worker node at `/external` | Jenkins home (`jenkins-volume`, 20Gi PV) and agent workspace (`jenkins-agent-volume`, 60Gi PV) |
| `/var/run/docker.sock` | worker node, and from there the Jenkins agent pod | lets Jenkins jobs run Docker builds on the host daemon |

The data under `/localdisk` survives deleting the cluster. Harbor does not
use it: its volumes come from the default kind storage class and are lost
with the cluster. An init job in
each chart creates the volume directory and makes it world-writable
(`chmod -R 777`).

When that job fails, for example because the host directory is not
writable, `helm` gives up at its timeout with
`failed pre-install: ... timed out waiting for the condition` and leaves the
job (`jenkins-init-permissions` or `jenkins-agent-init-permissions`) behind.
Its log tells why: `kubectl logs job/jenkins-init-permissions`. The next
Helm run deletes the job before it creates a new one, so
`jenkins-install.sh` and `jenkins-agent-install.sh` print the last lines of
that log first when they find such a job.

Host ports, all bound on `0.0.0.0` and forwarded to the control-plane node:

| Port | Use |
|------|-----|
| 80 | ingress-nginx HTTP (Jenkins, Harbor) |
| 443 | ingress-nginx HTTPS |
| 8080, 5000, 50000 | mapped by `kind-config.yaml`; nothing installed by this repository listens on them |

## Local charts

Both charts are linted and rendered with `helm lint` and `helm template`.
Useful values:

- `jenkins-helm`: `image.*`, `controller.prefix`,
  `controller.ingress.enabled`, `controller.ingress.ingressClassName`,
  `persistence.enabled`, `persistence.size`. Jenkins is served under the
  `controller.prefix` path, `/jenkins` by default; the agent URL has to
  follow a change of the prefix.
  The pod has a startup and a readiness probe on `<prefix>/login`, so
  `helm install --wait` returns only once Jenkins answers; their timing is
  under `controller.startupProbe` and `controller.readinessProbe` (the
  default allows 5 minutes for the first boot).
- `jenkins-agent-helm`: `image.*`, `agent.name`, `agent.jenkinsUrl`,
  `agent.secret`, `agent.workingDir`, `persistence.*`.

With `persistence.enabled=false` the charts use an `emptyDir` instead of the
host directory.

## Teardown

```sh
./kind-cluster-delete.sh
sudo rm -rf /localdisk/external /localdisk/external-worker   # optional: also delete Jenkins data
```

To remove a single component instead, use `helm uninstall <release>`
(`jenkins`, `jenkins-agent`, `harbor`, `metrics-server -n kube-system`) or
`kubectl delete --ignore-not-found -f` with the manifest URL the install
script applied; without `--ignore-not-found` the command fails for
ingress-nginx, whose manifest lists two jobs that are already gone. The
install script can be run again afterwards. `helm uninstall harbor` keeps
Harbor's volume claims, and with them the pushed images, for the next
install; `kubectl delete pvc` removes them.

## Checks

The `Lint` GitHub Actions workflow runs `bash -n` and `shellcheck` on the
scripts, `helm lint` / `helm template` on the two local charts, and
[kubeconform](https://github.com/yannh/kubeconform) `-strict` on the rendered
manifests, which rejects unknown or misspelled fields. The MetalLB resources
in `metallb-config.yaml` are custom resources without a published schema, so
kubeconform only checks that the file parses. The same checks can be run
locally:

```sh
shellcheck -x ./*.sh
helm lint --strict jenkins-helm jenkins-agent-helm
helm template test jenkins-helm | kubeconform -strict -summary -kubernetes-version 1.37.0 -
helm template test jenkins-agent-helm | kubeconform -strict -summary -kubernetes-version 1.37.0 -
kubeconform -strict -summary -ignore-missing-schemas metallb-config.yaml
```

## Known limitations

- **ingress-nginx is retired.** The upstream project stopped maintenance in
  March 2026 and its repository is archived; `controller-v1.15.1` is the
  last release and gets no further bug or security fixes. It still works for
  a local sandbox, but a Gateway API implementation is the long-term
  replacement.
- The scripts for ingress-nginx, MetalLB, the address pool, metrics-server,
  Jenkins and the Jenkins agent were run on a live cluster (kind 0.33.0,
  Kubernetes 1.37.0) with the pinned versions; the Jenkins, agent and
  metrics-server scripts were also run a second time. The agent pod reaches
  the controller through the in-cluster URL, but against a fresh Jenkins the
  committed secret is refused (WebSocket handshake answered with 400) until
  the agent is created in Jenkins and its secret is passed in.
  `harbor-install.sh` (chart 1.20.0) and `harbor-host-bind-all-change.sh`
  were run, twice each, on a single-node cluster of the same versions with
  ingress-nginx: all Harbor pods became ready, the portal answered through
  the ingress, and `/v2/` answered 401 without and 200 with the default
  admin credentials. On a two-node cluster of the same versions (containerd
  2.3.4) an image was pushed with Docker through `localhost`, into the
  public `library` project and into a private project, and pulled by pods
  as `harbor.local/...` after `harbor-node-hosts-install.sh`; this also
  worked after a second run of `harbor-install.sh` and after
  `helm uninstall harbor` followed by a new install. Docker with the name
  `harbor.local` and `insecure-registries` was not tried, and the Jenkins
  scripts were not run again.
- **The default agent image does not work with the default Jenkins.**
  `ionutnechitaintel/inbound-agent:bookworm-plus` runs Java 17, and
  Jenkins `2.580.3-lts` only accepts agents with Java 21 or newer: with a
  valid secret the agent connects, fails with
  `UnsupportedClassVersionError` and is disconnected again, every ten
  seconds. `jenkins-agent-install.sh` reports this as a failure. With
  `jenkins/inbound-agent:latest-jdk21` in `image.repository` and
  `image.tag` the agent came online in the same test; that image lacks
  whatever the `bookworm-plus` image adds.
- `kind-config.yaml` configures the registry through the containerd
  `io.containerd.grpc.v1.cri` registry mirror settings. containerd 2.3.4,
  which kind 0.33.0 ships, still applies them but warns that they are
  deprecated and will be removed in containerd 2.4 in favour of
  `config_path`; a kind release with that containerd needs the Harbor
  settings rewritten.
- The Jenkins agent mounts the host Docker socket, which gives Jenkins jobs
  root-equivalent access to the host.
- The agent Deployment references an image pull secret named
  `harbor-secret` that nothing in this repository creates. Kubernetes
  ignores a missing pull secret for public images.
- `harbor/values.yaml` still has `chartmuseum` and `notary` settings; recent
  Harbor charts no longer ship these components and ignore the keys.
- The `controller.adminUser`, `controller.adminPassword` and
  `controller.ingress.hostName` values of `jenkins-helm` have no effect on
  the stock Jenkins image or the rendered ingress.
- Everything is served over plain HTTP with default passwords.
