#!/usr/bin/env bash
# Signature admission tests against a cluster prepared by kind-up.sh.
#
# The cases use real images in GHCR, because a signature cannot be faked.
#
# Usage: signature-tests.sh <signed-release-ref>
#   signed-release-ref  a digest that image-sign.yml signed at a v* tag.
set -euo pipefail

RELEASE_IMAGE="${1:?usage: signature-tests.sh <registry/repository@sha256:digest>}"
NAMESPACE="${APP_NAMESPACE:-devsecops-demo}"
REPOSITORY="ghcr.io/ignatius-kevin-wijaya/devsecops-demo"

# v0.1.0-rc.1: pushed, then stopped by the Trivy gate, so it was never signed.
UNSIGNED_IMAGE="${REPOSITORY}@sha256:6f0a949989e4cfeca29b02da4721ea9bb91ffb7d79a283377340e02b25afd155"
# Signed by image-sign.yml called from a branch, on purpose.
BRANCH_SIGNED_IMAGE="${REPOSITORY}@sha256:0c47cf0a455f997a9fc19297c5d16f270dc779f0a1b80780366af2d8e7775113"

# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "Signature tests in namespace ${NAMESPACE} (server-side dry run)"
echo

expect_admitted "Release signed at a v* tag" "$NAMESPACE" \
  "$(with_image "$RELEASE_IMAGE")"
expect_denied "Unsigned image" "attestation keyless validation failed" "$NAMESPACE" \
  "$(with_image "$UNSIGNED_IMAGE")"
expect_denied "Signed from a branch" "image-sign.yml@refs/heads/fixture/signed-from-branch" "$NAMESPACE" \
  "$(with_image "$BRANCH_SIGNED_IMAGE")"

finish "signature admission"
