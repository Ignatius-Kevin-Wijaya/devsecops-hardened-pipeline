# Threat Model

## Assets

- Source code and workflow definitions in this repository
- Container images pushed to the registry
- SBOM artifacts, SLSA provenance and Cosign attestations
- Deployment-time credentials issued by Vault
- Kubernetes manifests and the cluster admission policy set

## Threat Actors

- External attacker reading public git history for leaked credentials
- Malicious contributor or compromised dependency attempting source-level injection
- Registry attacker attempting to swap or replay container images
- Overprivileged CI job or third-party action consuming secrets it should not have
- Cluster operator or application team accidentally deploying an unsafe manifest

## Control Mapping

| Threat | Primary control | What it does not solve |
| --- | --- | --- |
| Secret committed to git | Gitleaks in pre-commit and full-history CI scan | Cannot rotate secrets for you after exposure |
| Unsafe data flow in app code | Semgrep custom taint rule | Does not prove runtime exploitability |
| Vulnerable packages and insecure manifests | Trivy image and IaC scanning | Cannot guarantee the scanned tag is what runs unless deployment is pinned by digest |
| Unknown component inventory | Syft CycloneDX SBOM | Does not itself block deployment |
| Image tampering after push | Cosign keyless signing and verify-before-deploy | Does not protect unsigned images if verification is skipped |
| A signature made from an unreviewed branch | The verifier accepts the signer identity only at a `v*` tag | Does not stop someone who is allowed to create `v*` tags |
| A release started, moved or replaced without permission | Tag ruleset: only admins create `v*` tags, nobody moves or deletes them | A repository admin can turn the ruleset off |
| A branch job using the release identity | The `kind-ci` environment accepts `v*` tags only | Does not restrict jobs that need no environment |
| An image published before it passed the checks | Push by digest; tags are added after scan, signing and deploy | The untagged digest is still pullable by someone who knows it |
| Another repository calling the public signing or build workflow | Verifiers pin both the signer and the caller; admission requires provenance that names this repository (ADR-008) | Any verifier that checks the signer identity alone accepts images built by any caller |
| An image built by hand, somewhere else or from a branch | Admission requires SLSA provenance from `image-build.yml` at a `v*` tag | Does not say the source code is safe |
| A scanner that silently stops finding anything | Each scan job first plants what it must catch and requires a failure | Covers one planted case per gate, not every rule |
| Static CI secret sprawl | Vault JWT auth with short-lived credentials | Still depends on Vault availability and correct auth role binding |
| Insecure runtime manifests | Gatekeeper admission policies | Does not replace upstream CI checks or cryptographic signature verification |
| An unsigned or branch-signed image applied straight to the cluster | policy-controller requires a release signature at admission (ADR-007) | Only in namespaces labelled for it |
| A security webhook that is down | Both webhooks fail closed | Blocks legitimate changes until the webhook is back |

## Residual Risk

- The deploy target is a throwaway kind cluster inside the release job (ADR-006). No long-lived environment exists, and no cluster credentials are stored in this repository.
- kind's default `kindnet` CNI accepts `k8s/networkpolicy.yml` at the API server without enforcing packet-level `NetworkPolicy` rules; live network isolation requires a policy-enforcing CNI (such as Cilium or Calico).
- The release job's Vault is a dev-mode server inside the job (ADR-003). It proves the OIDC login, role binding and policy, not the operation of a real Vault.
- Admission verification depends on the registry and Sigstore's public services being reachable; without them new pods are refused.
- The build workflow, the source and the admission policy live in one repository, so whoever can change it can change all three (ADR-008).
- GitHub-hosted runners and third-party actions remain part of the trust boundary even with pinned SHAs and minimal permissions.
- The sample application is intentionally small, so the SAST and runtime policy coverage demonstrates patterns more than broad application attack surface.
