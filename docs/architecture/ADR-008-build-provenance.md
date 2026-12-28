# ADR-008: SLSA Build Provenance, Checked at Admission

**Status:** Accepted. Closes the gap recorded in [ADR-007](ADR-007-signature-verification-at-admission.md).

**Context:** A signature said that `image-sign.yml` signed a digest. It did not
say which repository, commit or workflow produced the image. `image-sign.yml` is
public, so another repository could call it and get a genuine signature from the
same signer.

**Decision:**

- Build in a reusable workflow, `image-build.yml`. It pushes by digest and signs
  [SLSA provenance](https://slsa.dev/spec/v1.0/provenance) with `actions/attest`.
  This is [GitHub's documented route to SLSA v1 Build Level 3](https://docs.github.com/actions/security-guides/using-artifact-attestations-and-reusable-workflows-to-achieve-slsa-v1-build-level-3).
- At admission, `policies/sigstore/build-provenance.yaml` requires provenance
  that was signed by `image-build.yml` at a `v*` tag **and** names this
  repository as its source.
- The deploy job verifies the same with `gh attestation verify`, and also pins
  the tag and the commit being released.

The two fields a verifier needs:

| Field | Says | Comes from |
| --- | --- | --- |
| Certificate identity (`builder.id`) | Which workflow built it | `image-build.yml` and its ref |
| `externalParameters.workflow.repository` | Which repository asked | The caller |

**Alternatives considered:**

| Option | Why not |
| --- | --- |
| Check the signer identity only | It is the same for every caller, which is the gap. |
| Check the caller only in the pipeline | A check in the pipeline is skipped by every other way into the cluster. |
| `slsa-github-generator` | Another third-party trust root for something GitHub now does itself. |

**Consequences:**

- **Positive:** The cluster refuses an image from another repository, from a
  branch, or without provenance. The tests show each case.
- **Negative:** Releases before v0.4.0 have no provenance, so this cluster
  refuses them. A rollback that far needs a rebuild.
- **Negative:** The builder and the source live in one repository. Whoever can
  change this repository can change both. A separate builder repository with its
  own reviewers would give stronger isolation.
- **Negative:** Nobody has audited the SLSA level. Provenance proves where an
  image came from, not that the source code is safe.
- **Negative:** The rule reads field names from GitHub's provenance format. A
  format change would make it refuse everything, which the tests would show.
