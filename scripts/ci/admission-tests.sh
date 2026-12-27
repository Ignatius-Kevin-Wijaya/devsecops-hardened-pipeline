#!/usr/bin/env bash
# Gatekeeper admission tests against a cluster prepared by kind-up.sh.
#
# They run in their own namespace, which has no signature rule, so every result
# here comes from Gatekeeper alone. signature-tests.sh covers the signatures.
#
# Usage: admission-tests.sh <trusted-image-ref>
#   trusted-image-ref  an image from the trusted registry, pinned by digest.
#                      Dry runs never pull, so the digest does not have to exist.
set -euo pipefail

TRUSTED_IMAGE="${1:?usage: admission-tests.sh <registry/repository@sha256:digest>}"
NAMESPACE="${GATEKEEPER_TEST_NAMESPACE:-gatekeeper-tests}"

# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [[ "$TRUSTED_IMAGE" != *@sha256:* ]]; then
  echo "trusted-image-ref must be pinned by digest: $TRUSTED_IMAGE" >&2
  exit 2
fi
DIGEST="${TRUSTED_IMAGE##*@}"
TAG_ONLY_IMAGE="${TRUSTED_IMAGE%@*}:v0.0.0" # same repository, referenced by tag
MALFORMED_DIGEST_IMAGE="${TRUSTED_IMAGE%@*}@sha256:not-a-valid-digest" # wrong digest format
FOREIGN_IMAGE="docker.io/library/nginx@${DIGEST}" # pinned, but not from the trusted registry
CONTAINER_PATH="/spec/template/spec/containers/0"

without_field() {
  with_image "$TRUSTED_IMAGE" |
    kubectl patch --local -f - --type=json -p "[{\"op\": \"remove\", \"path\": \"$1\"}]" -o yaml
}

echo "Gatekeeper tests in namespace ${NAMESPACE} (server-side dry run)"
echo

expect_admitted "Trusted registry, pinned by digest" "$NAMESPACE" \
  "$(with_image "$TRUSTED_IMAGE")"
expect_denied "Trusted registry, tag only" "must be pinned by digest" "$NAMESPACE" \
  "$(with_image "$TAG_ONLY_IMAGE")"
expect_denied "Trusted registry, malformed digest" "must be pinned by digest" "$NAMESPACE" \
  "$(with_image "$MALFORMED_DIGEST_IMAGE")"
expect_denied "Foreign registry, pinned by digest" "must come from an approved registry prefix" "$NAMESPACE" \
  "$(with_image "$FOREIGN_IMAGE")"
expect_denied "runAsNonRoot removed" "[require-runasnonroot]" "$NAMESPACE" \
  "$(without_field "${CONTAINER_PATH}/securityContext/runAsNonRoot")"
expect_denied "Resource limits removed" "[require-resource-limits]" "$NAMESPACE" \
  "$(without_field "${CONTAINER_PATH}/resources/limits")"

finish "Gatekeeper admission"
