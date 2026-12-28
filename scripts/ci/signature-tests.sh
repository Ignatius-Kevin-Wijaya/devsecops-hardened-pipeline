#!/usr/bin/env bash
# Signature and provenance admission tests against a cluster prepared by
# kind-up.sh.
#
# The cases use real images in GHCR, because a signature cannot be faked.
#
# Usage: signature-tests.sh <release-ref>
#   release-ref  a digest that image-build.yml built and image-sign.yml signed,
#                both at a v* tag.
set -euo pipefail

RELEASE_IMAGE="${1:?usage: signature-tests.sh <registry/repository@sha256:digest>}"
NAMESPACE="${APP_NAMESPACE:-devsecops-demo}"
PROVENANCE_POLICY="${PROVENANCE_POLICY:-policies/sigstore/build-provenance.yaml}"
REPOSITORY="ghcr.io/ignatius-kevin-wijaya/devsecops-demo"

# v0.1.0-rc.1: pushed, then stopped by the Trivy gate, so it was never signed.
UNSIGNED_IMAGE="${REPOSITORY}@sha256:6f0a949989e4cfeca29b02da4721ea9bb91ffb7d79a283377340e02b25afd155"
# Signed by image-sign.yml called from a branch, on purpose.
BRANCH_SIGNED_IMAGE="${REPOSITORY}@sha256:0c47cf0a455f997a9fc19297c5d16f270dc779f0a1b80780366af2d8e7775113"
# v0.3.0: properly signed, released before provenance existed.
NO_PROVENANCE_IMAGE="${REPOSITORY}@sha256:acc6fda496d61dd16095d6a7c8828a5583a6976db9423bcdf1402b0a70e78b3c"
# Built by image-build.yml called from a branch, on purpose.
BRANCH_BUILT_IMAGE="${REPOSITORY}@sha256:a415167bfdbedd8c94e8694a7f098f9c34235caf65ab548fba53519868d5c7bf"

# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# wait_until_release <admitted|denied> (a changed policy takes a few seconds)
wait_until_release() {
  local deadline=$((SECONDS + 90)) state
  while true; do
    if dry_run "$NAMESPACE" <<<"$release_manifest" >/dev/null; then state=admitted; else state=denied; fi
    [[ "$state" == "$1" ]] && return 0
    if ((SECONDS >= deadline)); then
      echo "The release was still ${state} after 90s, expected ${1}" >&2
      return 1
    fi
    sleep 2
  done
}

echo "Signature and provenance tests in namespace ${NAMESPACE} (server-side dry run)"
echo

release_manifest=$(with_image "$RELEASE_IMAGE")

expect_admitted "Release built and signed at a v* tag" "$NAMESPACE" \
  "$release_manifest"
expect_denied "Unsigned image" "failed policy: require-release-signature" "$NAMESPACE" \
  "$(with_image "$UNSIGNED_IMAGE")"
expect_denied "Signed from a branch" "image-sign.yml@refs/heads/fixture/signed-from-branch" "$NAMESPACE" \
  "$(with_image "$BRANCH_SIGNED_IMAGE")"
expect_denied "Signed, but no provenance" "failed policy: require-build-provenance" "$NAMESPACE" \
  "$(with_image "$NO_PROVENANCE_IMAGE")"
expect_denied "Built from a branch" "image-build.yml@refs/heads/fixture/built-from-branch" "$NAMESPACE" \
  "$(with_image "$BRANCH_BUILT_IMAGE")"

# The source-repository check is all that stops another repository that calls
# image-build.yml. Prove it is really evaluated: make the rule expect another
# repository, and the genuine release must now be refused.
other_repository=$(sed 's|repository == "https://github\.com/[^"]*"|repository == "https://github.com/another-owner/another-repo"|' "$PROVENANCE_POLICY")
grep -q 'another-owner/another-repo' <<<"$other_repository" ||
  { echo "Could not rewrite the repository rule in ${PROVENANCE_POLICY}" >&2; exit 1; }
trap 'kubectl apply -f "$PROVENANCE_POLICY" >/dev/null' EXIT
kubectl apply -f - <<<"$other_repository" >/dev/null
wait_until_release denied
expect_denied "Provenance names another repository" "failed evaluating rego policy for type built-from-this-repository" "$NAMESPACE" \
  "$release_manifest"
kubectl apply -f "$PROVENANCE_POLICY" >/dev/null
trap - EXIT
wait_until_release admitted

finish "signature and provenance admission"
