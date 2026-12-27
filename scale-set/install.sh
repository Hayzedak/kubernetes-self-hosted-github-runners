#!/usr/bin/env bash
# Install the ARC controller and one runner scale set with Helm.
#
# GitHub App credentials come from the environment, so they never land in Git
# or shell history:
#   export GITHUB_APP_ID=123456 GITHUB_APP_INSTALLATION_ID=7890123
#   export GITHUB_APP_PRIVATE_KEY_FILE=~/Downloads/my-arc-app.private-key.pem
#   ./scale-set/install.sh
set -euo pipefail

ARC_VERSION="0.15.1"
CHARTS="oci://ghcr.io/actions/actions-runner-controller-charts"
CONTROLLER_NS="arc-systems"
RUNNERS_NS="arc-runners"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

: "${GITHUB_APP_ID:?set GITHUB_APP_ID}"
: "${GITHUB_APP_INSTALLATION_ID:?set GITHUB_APP_INSTALLATION_ID}"
: "${GITHUB_APP_PRIVATE_KEY_FILE:?set GITHUB_APP_PRIVATE_KEY_FILE}"
[[ -r "${GITHUB_APP_PRIVATE_KEY_FILE}" ]] || { echo "cannot read ${GITHUB_APP_PRIVATE_KEY_FILE}" >&2; exit 1; }

echo "==> ARC controller ${ARC_VERSION}"
helm upgrade --install arc "${CHARTS}/gha-runner-scale-set-controller" \
  --version "${ARC_VERSION}" --namespace "${CONTROLLER_NS}" --create-namespace \
  --values "${HERE}/controller-values.yaml" --wait

echo "==> GitHub App secret in ${RUNNERS_NS}"
kubectl create namespace "${RUNNERS_NS}" --dry-run=client -o yaml | kubectl apply -f -
kubectl -n "${RUNNERS_NS}" create secret generic arc-github-app \
  --from-literal=github_app_id="${GITHUB_APP_ID}" \
  --from-literal=github_app_installation_id="${GITHUB_APP_INSTALLATION_ID}" \
  --from-file=github_app_private_key="${GITHUB_APP_PRIVATE_KEY_FILE}" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "==> Runner scale set"
helm upgrade --install k8s-runners "${CHARTS}/gha-runner-scale-set" \
  --version "${ARC_VERSION}" --namespace "${RUNNERS_NS}" \
  --values "${HERE}/runner-set-values.yaml" --wait

echo "==> Done. The listener pod should be Running:"
kubectl -n "${CONTROLLER_NS}" get pods
