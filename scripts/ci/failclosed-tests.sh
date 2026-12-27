#!/usr/bin/env bash
# A security webhook that is down must block requests, not let them through.
# Stop each webhook, send a request that would normally pass, expect a refusal,
# then start the webhook again.
#
# Usage: failclosed-tests.sh <signed-release-ref>
set -euo pipefail

RELEASE_IMAGE="${1:?usage: failclosed-tests.sh <registry/repository@sha256:digest>}"
SIGNED_NAMESPACE="${APP_NAMESPACE:-devsecops-demo}"
GATEKEEPER_NAMESPACE="${GATEKEEPER_TEST_NAMESPACE:-gatekeeper-tests}"

# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# stop <namespace> <deployment> <pod-selector>
stop() {
  kubectl -n "$1" scale "deployment/$2" --replicas=0 >/dev/null
  local deadline=$((SECONDS + 120))
  while [[ -n "$(kubectl -n "$1" get pods -l "$3" -o name)" ]]; do
    if ((SECONDS >= deadline)); then
      echo "Pods of $2 did not stop" >&2
      return 1
    fi
    sleep 2
  done
}

# start <namespace> <deployment>
start() {
  kubectl -n "$1" scale "deployment/$2" --replicas=1 >/dev/null
  kubectl -n "$1" rollout status "deployment/$2" --timeout=180s >/dev/null
}

echo "Fail-closed tests (server-side dry run)"
echo

manifest=$(with_image "$RELEASE_IMAGE")

stop gatekeeper-system gatekeeper-controller-manager control-plane=controller-manager
expect_denied "Gatekeeper down" 'failed calling webhook "validation.gatekeeper.sh"' \
  "$GATEKEEPER_NAMESPACE" "$manifest"
start gatekeeper-system gatekeeper-controller-manager

stop cosign-system policy-controller-webhook app.kubernetes.io/name=policy-controller
expect_denied "policy-controller down" 'failed calling webhook "policy.sigstore.dev"' \
  "$SIGNED_NAMESPACE" "$manifest"
start cosign-system policy-controller-webhook

finish "fail-closed"
