# Self-hosted GitHub Actions runners on Kubernetes (ARC)

[![ci](https://github.com/Hayzedak/kubernetes-self-hosted-github-runners/actions/workflows/ci.yml/badge.svg)](https://github.com/Hayzedak/kubernetes-self-hosted-github-runners/actions/workflows/ci.yml)

Autoscaling, ephemeral GitHub Actions runners on any Kubernetes cluster, using
**Actions Runner Controller (ARC) with runner scale sets**, the mode GitHub
develops and supports. Each job gets a fresh pod that is deleted when the job
ends, and the pool scales to zero when nothing is queued.

```mermaid
flowchart LR
  gh[GitHub org<br/>queued jobs] -- long poll --> listener[Listener pod<br/>arc-systems]
  listener -- desired runners --> ctrl[ARC controller]
  ctrl -- creates / deletes --> pods[Ephemeral runner pods<br/>arc-runners]
  pods -- register, run one job, exit --> gh
```

| Path | What |
|---|---|
| [`scale-set/`](scale-set/) | Helm values for the controller and one runner scale set, plus `install.sh` |
| [`examples/workflow.yml`](examples/workflow.yml) | A workflow that runs on the scale set |
| [`legacy/`](legacy/) | The original community-mode setup (`actions.summerwind.dev`), kept for reference |

## Why runner scale sets

- **Ephemeral runners**: one job per pod, so no state, credentials or caches leak from one job to the next.
- **Scale to zero**: `minRunners: 0`, `maxRunners: 5`. The listener asks GitHub for the queue length
  directly (no webhook, no polling of the REST API), so scale-up starts within seconds.
- **GitHub App auth** instead of a personal access token: scoped to the org, not tied to a
  person, short-lived installation tokens, higher API rate limits.
- **Supported**: the `actions.summerwind.dev` CRDs in `legacy/` are the older community mode;
  new features land in scale sets only.

## Prerequisites

- A Kubernetes cluster (kind, minikube, EKS, AKS, GKE) and `kubectl`, Helm 3.8+
- A GitHub organization you administer

## 1. Create a GitHub App

Org **Settings → Developer settings → GitHub Apps → New GitHub App**:

- Homepage URL: anything (for example this repo); **Webhook**: untick *Active*
- **Organization permissions → Self-hosted runners: Read and write**
- Create it, note the **App ID**, generate a **private key** (`.pem`), then **Install App** on
  the org. The installation ID is the number at the end of the installation page URL.

<details>
<summary>Using a personal access token instead (quick tests only)</summary>

A fine-grained PAT with org permission *Self-hosted runners: Read and write* works too. Create the
secret with `--from-literal=github_token=...` instead of the three `github_app_*` keys.
PATs belong to a person and expire, so prefer the App for anything shared.
</details>

## 2. Install

```bash
# Point githubConfigUrl in scale-set/runner-set-values.yaml at your org first
export GITHUB_APP_ID=123456
export GITHUB_APP_INSTALLATION_ID=7890123
export GITHUB_APP_PRIVATE_KEY_FILE=~/Downloads/my-arc-app.private-key.pem
./scale-set/install.sh
```

The script installs the controller (`arc-systems`), creates the App secret in `arc-runners` from
your environment (never from a file in Git), and installs the `k8s-runners` scale set. ARC is
pinned to chart version `0.15.1` and the runner image to `2.339.1`.

Check it:

```bash
kubectl -n arc-systems get pods          # controller + k8s-runners-...-listener
kubectl -n arc-runners get pods -w        # runner pods appear when jobs are queued
```

The scale set also shows up under org **Settings → Actions → Runners**.

## 3. Use it

```yaml
jobs:
  build:
    runs-on: k8s-runners   # = runnerScaleSetName
```

See [`examples/workflow.yml`](examples/workflow.yml). Queue a run and watch a pod get created,
run the job, and disappear.

## Security notes

- Runner pods run as a non-root user with no privilege escalation and all capabilities dropped,
  under a service account with no permissions.
- There's no Docker-in-Docker by default. Jobs that need `services:` or container actions need
  `containerMode: dind` (a privileged sidecar: only on dedicated nodes) or `containerMode: kubernetes`
  (each job container becomes its own pod). Pick per scale set; see the comment in
  `runner-set-values.yaml`.
- Use **runner groups** to limit which repositories can target a scale set, and never point
  self-hosted runners at public repositories, where any fork PR could run code on them.

## Troubleshooting

| Symptom | Check |
|---|---|
| No listener pod | `kubectl -n arc-systems logs deploy/arc-gha-rs-controller`. Usually a wrong `githubConfigUrl` or a secret key name. |
| Listener `401/403` | The App isn't installed on the org, or is missing *Self-hosted runners: Read and write*. |
| Jobs stay queued | `runs-on` must equal `runnerScaleSetName`; the repo must be allowed by the runner group. |
| Pods `Pending` | Not enough CPU/memory for the runner's requests (500m / 1Gi). |

## Cleanup

```bash
helm -n arc-runners uninstall k8s-runners   # first: lets ARC deregister the scale set
helm -n arc-systems uninstall arc
kubectl delete namespace arc-runners arc-systems
```

## CI

Every push lints the YAML and shell, renders both charts with this repo's values
(`helm template` against the pinned chart version), and validates the output plus the legacy
manifests with `kubeconform` against Kubernetes 1.35 and the ARC CRD schemas.

## License

[MIT](LICENSE)
