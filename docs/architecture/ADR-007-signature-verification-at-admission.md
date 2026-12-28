# ADR-007: Signature Verification at Admission

**Status:** Accepted. Changes the split described in [ADR-004](ADR-004-opa-policy-scope.md).

**Context:** The deploy job verified the signature before applying a manifest.
The cluster did not. Gatekeeper checks the registry prefix and the digest, so
anyone who could push to the registry path and reach the API server could run an
unsigned image. A check that lives only in the pipeline is skipped by every
other way into the cluster.

**Decision:** Verify in the cluster with Sigstore policy-controller, next to
Gatekeeper.

- `policies/sigstore/release-signature.yaml` requires a claim about the image
  digest, signed by `image-sign.yml` in this repository at a `v*` tag.
- The rule applies to namespaces labelled `policy.sigstore.dev/include=true`.
  An image there that matches no rule is denied.
- Both admission webhooks fail closed. Gatekeeper ships fail-open, so
  `kind-up.sh` changes that, only for the kinds the constraints check, and
  leaves `kube-system`, `gatekeeper-system` and `cosign-system` out.

**Alternatives considered:**

| Option | Why not |
| --- | --- |
| Kyverno | A second general policy engine next to Gatekeeper. Its `ImageValidatingPolicy` also has an open bug that can accept the wrong signer ([kyverno#18759](https://github.com/kyverno/kyverno/issues/18759)). |
| Gatekeeper with an external data provider (Ratify) | More moving parts for one check. |

**Why the rule checks an attestation:** cosign v3 stores signatures and
attestations as Sigstore bundles. policy-controller 0.15.1 verifies bundled
attestations, but answers `bundle support for image signatures is not yet
implemented` for signatures. An attestation is a signature over the image digest
with a statement attached, so requiring the SBOM attestation gives the same
guarantee about who signed which digest.

**Consequences:**

- **Positive:** An unsigned image, or one signed from a branch, is refused by
  the cluster itself. CI proves both on every pull request with real images.
- **Positive:** A stopped webhook blocks changes instead of letting them through.
- **Negative:** Admission now depends on the registry and on Sigstore's public
  services. If they are unreachable, new pods are refused.
- **Negative:** The rule checks who signed, not which repository asked for the
  signature. `image-sign.yml` is public, so another repository could call it at a
  `v*` tag. It still cannot push to this registry path without credentials for
  it. Signed provenance that names the calling repository closes this:
  [ADR-008](ADR-008-build-provenance.md) adds it.
- **Negative:** Fail-closed webhooks can block a real cluster during an outage of
  the webhook. Run at least two replicas and keep the system namespaces out.
