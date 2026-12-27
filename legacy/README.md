# Legacy: community-mode ARC (`actions.summerwind.dev`)

This is the original 2024 setup from this repository: `RunnerDeployment` plus
`HorizontalRunnerAutoscaler` from the community-maintained ARC, authenticated with
a personal access token. It's kept for reference. New installs should use the
runner scale sets in [`../scale-set`](../scale-set), which GitHub supports.

Fixed since then: the autoscaler's `scaleTargetRef` pointed at `example-runnerdeploy`
instead of `hng-runnerdeploy`, so it never found its target and never scaled.

| Legacy (this folder) | Runner scale sets |
|---|---|
| `RunnerDeployment` + `HorizontalRunnerAutoscaler` CRDs | `AutoscalingRunnerSet`, managed by Helm |
| Scales on polling of the REST API (or webhooks) | Listener long-polls GitHub's scale set API |
| Runners labelled `self-hosted, linux, x64` | `runs-on: <scale set name>` |
| PAT or App, cert-manager required | App or PAT, no cert-manager |
| Community maintained | Maintained by GitHub |

If you still run this mode, the original instructions were: install cert-manager, install
`actions-runner-controller.yaml` (v0.25.2), create the `controller-manager` secret with a
token in `actions-runner-system`, then `kubectl apply -f runner-deployment.yaml`.
