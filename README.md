<h1 align="center">DevSecOps Hardened Pipeline</h1>

<p align="center">
  Reusable GitHub Actions workflows that scan, sign, attest and deploy a small Flask service.<br>
  Every release runs the whole chain on a kind cluster, with Gatekeeper enforcing admission policy.
</p>

<p align="center">
  <a href="https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <a href="https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline?sort=semver"></a>
  <a href="LICENSE"><img alt="License: Apache-2.0" src="https://img.shields.io/github/license/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline"></a>
</p>

<p align="center">
  <a href="#release-evidence">Evidence</a> ·
  <a href="#pipeline-at-a-glance">Pipeline</a> ·
  <a href="#security-controls">Controls</a> ·
  <a href="#what-each-run-proves">What a run proves</a> ·
  <a href="#design-decisions">Decisions</a> ·
  <a href="#reusing-the-workflows-from-another-repository">Reuse</a> ·
  <a href="#run-it-locally">Run locally</a>
</p>

## What you get

| Stage | What happens |
| --- | --- |
| **Scan** | Gitleaks, Semgrep and Trivy check every push and pull request. |
| **Build** | The image is pushed to GHCR by digest, with no tag, and scanned again. It is tagged only after every check passes. |
| **Prove** | Syft writes a CycloneDX SBOM. Cosign signs the image and attests the SBOM, keyless. |
| **Deploy** | A kind cluster is created inside the release job. Signatures are verified, the job logs in to Vault with its OIDC token, and the manifest is applied. |
| **Enforce** | Gatekeeper denies root containers, missing limits, and images that are untrusted or not pinned by digest. |
| **Reuse** | `security-scan.yml` and `image-sign.yml` can be called from other repositories. |

The trade-off behind each control is written down in an [ADR](#design-decisions).

## Release evidence

**[v0.1.1](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/releases/tag/v0.1.1)** passed all 9 jobs of its [release run](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/actions/runs/50730468490):

| Artifact | Where |
| --- | --- |
| Signed image | [`ghcr.io/ignatius-kevin-wijaya/devsecops-demo@sha256:774938dffc292c74f4491db8c65e1e2e39e7ce5b56ae95385e0fcf40bcf1e029`](https://github.com/users/Ignatius-Kevin-Wijaya/packages/container/package/devsecops-demo) |
| CycloneDX SBOM | [sbom-v0.1.1.cyclonedx.json](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/releases/download/v0.1.1/sbom-v0.1.1.cyclonedx.json), also attested to the image |
| Deploy on kind | [Deploy job log](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/actions/runs/50730468490/job/156543936295): signature and attestation verified, Vault OIDC login, 6 of 6 admission tests, rollout, smoke test |

<details>
<summary><b>Release history</b></summary>

<br>

| Version | Result | Note |
| --- | --- | --- |
| [v0.1.1](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/releases/tag/v0.1.1) | All 9 jobs green | Release after the [CI hardening](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/pull/6): pinned action SHAs, checksum-verified tool downloads, SBOM attestation check, stricter digest rule |
| [v0.1.1-rc.1](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/releases/tag/v0.1.1-rc.1) | All 9 jobs green | First run of the release path after the hardening ([run](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/actions/runs/50729570868)) |
| [v0.1.0](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/releases/tag/v0.1.0) | All 9 jobs green | First full release ([run](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/actions/runs/44567830532), [deploy log](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/actions/runs/44567830532/job/135715839011), image `sha256:c7d8ed92e55ac17668d874e475b35452d34a0ff840c430bacf9a090d02e4456c`) |

The release candidates before v0.1.0 each failed on a step that had never run before. Each failure was fixed in a pull request:

| Failure | Fix |
| --- | --- |
| The Trivy gate ignored its severity filter for SARIF output | [#2](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/pull/2) |
| Vault rejected the role definition | [#3](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/pull/3) |
| The admission tests broke on an already-rendered manifest | [#4](https://github.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/pull/4) |

</details>

## Pipeline at a glance

```mermaid
flowchart TD
    Dev([Push or PR]) --> CI
    Tag([v* tag]) --> Release

    subgraph CI[CI workflow: every push and PR]
        direction TB
        GL[Gitleaks]
        SG[Semgrep]
        TI[Trivy image and IaC]
        AT[Admission tests on kind]
    end

    subgraph Release[Release workflow]
        direction TB
        Scan[Same security scan] --> BP[Build and push by digest]
        BP --> TDG[Trivy digest scan]
        TDG --> SBOM[Syft SBOM]
        SBOM --> CS[Cosign sign and attest]
    end

    CS --> Deploy

    subgraph Deploy[Deploy job: kind cluster created in the job]
        direction TB
        Verify[Verify signature and SBOM attestation]
        Vault[Vault login with the job's OIDC token]
        GK[Gatekeeper: admission tests]
        Apply[Apply digest-pinned manifest and smoke test]
        Verify --> Vault --> GK --> Apply
    end

    Apply --> Promote[Tag the image] --> GHR([GitHub release with SBOM])

    classDef cTrigger fill:#e5e7eb,stroke:#6b7280,color:#111
    classDef cScan fill:#dbeafe,stroke:#2563eb,color:#111
    classDef cBuild fill:#fef3c7,stroke:#d97706,color:#111
    classDef cSign fill:#ede9fe,stroke:#7c3aed,color:#111
    classDef cShip fill:#dcfce7,stroke:#16a34a,color:#111
    class Dev,Tag cTrigger
    class GL,SG,TI,Scan,TDG cScan
    class BP,SBOM cBuild
    class CS,Verify cSign
    class AT,Vault,GK,Apply,Promote,GHR cShip
```

Colors: grey is a trigger, blue is a scan, yellow is a build step, purple is signing and verification, green is a deploy or admission step.

## Security controls

| Tool | What it protects | Threat addressed | Where it runs |
| --- | --- | --- | --- |
| **Gitleaks** | Git history and staged commits | Secret sprawl and accidental credential commits | Pre-commit and CI |
| **Semgrep** | Application source code | Committed secrets (blocking), taint-style command injection (blocking), advisory SAST findings | CI |
| **Trivy** | Container image and Kubernetes manifests | Vulnerable packages and insecure deployment configuration | CI and release (pushed digest) |
| **Syft** | Released container image | Missing software inventory and weak incident response visibility | Release |
| **Cosign** | Pushed image and SBOM attestation | Registry tampering and unsigned deployment artifacts | Release, verified before deploy |
| **Vault JWT auth** | Deployment-time secret access | Static CI secrets and long-lived tokens | Release deploy job |
| **Gatekeeper** | Cluster admission layer | Root containers, missing limits, untrusted or tag-only images | kind cluster in CI and in the release deploy |

## What each run proves

### On every push and pull request

`ci.yml` runs the security scan, ShellCheck and the admission tests. `scripts/ci/kind-up.sh` creates a kind cluster, installs Gatekeeper with the three constraints set to `deny`, and waits until each one denies requests. Then `scripts/ci/admission-tests.sh` sends the real Deployment to the API server as a server-side dry run, changing one thing per case:

| Case | Expected |
| --- | --- |
| Trusted registry, pinned by digest | admitted |
| Trusted registry, tag only | denied: must be pinned by digest |
| Trusted registry, malformed digest | denied: must be pinned by digest |
| Foreign registry, pinned by digest | denied: must come from an approved registry prefix |
| `runAsNonRoot` removed | denied by `require-runasnonroot` |
| Resource limits removed | denied by `require-resource-limits` |

### On a `v*` tag

`release.yml` runs the same scan, builds and pushes the image, scans the pushed digest, then creates the SBOM, signature and attestation. The deploy job works on a kind cluster created in the job:

1. **Verify.** The signature and SBOM attestation must come from `image-sign.yml` in this repository, at a `v*` tag, called by this repository. A signature made from a branch is rejected.
2. **Vault.** A dev-mode Vault is configured with `vault/config/jwt-auth-config.sh`, and its root token is revoked. The job logs in with its own OIDC token and reads `secret/ci/demo`. Reads elsewhere are denied. A role bound to `main` instead of the job's environment rejects the same token ([ADR-003](docs/architecture/ADR-003-vault-auth-method.md)).
3. **Admit.** The admission tests above run against the real digest.
4. **Deploy.** The manifest is applied, the rollout completes, and `/healthz`, `/readyz` and `/api/v1/info` answer through the Service.

The image gets its tags (`vX.Y.Z`, plus `latest` for a stable version) and the GitHub release is created, with the SBOM attached, only when every stage is green.

## Who can release

| Guard | Rule |
| --- | --- |
| Tag ruleset | Only repository admins can create a `v*` tag. Nobody can move or delete one. |
| `kind-ci` environment | Only `v*` tags can deploy to it, so only a release can get the identity Vault trusts. |
| Signer identity | Verification accepts `image-sign.yml` at a `v*` tag only. |
| Image tags | The image is untagged until scan, signing and deploy pass. A pre-release never moves `latest`. |

The first two are GitHub settings, not files in this repository. A fork has to set them again.

## Design decisions

| Question | Choice | ADR |
| --- | --- | --- |
| Where does the release deploy? | A kind cluster created inside the release job | [ADR-006](docs/architecture/ADR-006-kind-in-ci-deploy-target.md), replaces [ADR-001](docs/architecture/ADR-001-deployment-target.md) |
| How is the image signed? | Keyless, with Sigstore | [ADR-002](docs/architecture/ADR-002-keyless-signing-vs-keypair.md) |
| How does CI reach Vault? | JWT/OIDC login, not a static token | [ADR-003](docs/architecture/ADR-003-vault-auth-method.md) |
| What does Gatekeeper check? | Admission guardrails, not signatures | [ADR-004](docs/architecture/ADR-004-opa-policy-scope.md) |
| Which SBOM format? | CycloneDX | [ADR-005](docs/architecture/ADR-005-sbom-format-selection.md) |
| What is not solved? | Threats and the limits of each control | [Threat model](docs/threat-model.md) |

## Reusing the workflows from another repository

`security-scan.yml` and `image-sign.yml` can be called from other repositories. Pin them to a tag and pass the same tag as `policy-ref`, so the shared Semgrep rules, Gitleaks config and scripts come from the same version:

```yaml
jobs:
  scan:
    uses: Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/.github/workflows/security-scan.yml@<tag>
    with:
      image-name: my-app
      registry: ghcr.io/my-org
      policy-ref: <tag>
      source-path: app/          # defaults: src/, k8s/, Dockerfile, .
      k8s-path: deploy/
    permissions:
      contents: read
      security-events: write
```

Keyless certificates name the workflow that signed, which is `image-sign.yml` in this repository, not the caller. Anyone can call a public reusable workflow, so a verifier must check the caller too. The certificate also names the ref `image-sign.yml` was called at: pin it to a `v*` tag, or pass your own `certificate-identity-regexp`.

```bash
cosign verify \
  --certificate-identity-regexp '^https://github\.com/Ignatius-Kevin-Wijaya/devsecops-hardened-pipeline/\.github/workflows/image-sign\.yml@refs/tags/v' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-github-workflow-repository <caller-owner>/<caller-repo> \
  <image>@sha256:<digest>
```

`deploy.yml` is specific to this repository and is not meant to be called from elsewhere.

## Repository layout

```text
.
├── .github/workflows     ci, release, and the reusable scan, sign and deploy workflows
├── docs/architecture     ADRs
├── docs/threat-model.md
├── k8s                   Deployment, Service, NetworkPolicy
├── policies/gatekeeper   ConstraintTemplates and constraints
├── policies/semgrep      custom taint rule
├── scripts/ci            kind + Gatekeeper setup, admission tests
├── scripts/query-sbom.py
├── src                   Flask service
├── tests/semgrep         fixtures for the custom rule
└── vault/config          JWT auth setup and policy
```

## Run it locally

<details>
<summary><b>Run the service</b></summary>

<br>

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r src/requirements.txt
python3 src/app.py
```

| Endpoint | Purpose |
| --- | --- |
| `GET /healthz` | Liveness |
| `GET /readyz` | Readiness |
| `GET /api/v1/info` | Service info |

</details>

<details>
<summary><b>Run the security checks</b></summary>

<br>

```bash
docker build -t devsecops-demo:local .
python3 scripts/query-sbom.py sbom.cyclonedx.json
```

```bash
pre-commit run --all-files
semgrep scan --config policies/semgrep tests/semgrep
```

The admission tests also run locally on Linux x86-64 with Docker:

```bash
bash scripts/ci/kind-up.sh
bash scripts/ci/admission-tests.sh "ghcr.io/ignatius-kevin-wijaya/devsecops-demo@sha256:$(printf '0%.0s' $(seq 64))"
kind delete cluster --name devsecops-ci
```

</details>

## Deployment notes

- The checked-in manifest keeps a non-runnable `release-placeholder` tag. The deploy job replaces it with the pushed digest, and Gatekeeper would deny the placeholder anyway.
- The image runs as UID 10001 with a read-only root filesystem. gunicorn keeps its worker heartbeat files in `/dev/shm`. `pip` is removed from the runtime image.
- The kind cluster pulls the image with the deploy job's `GITHUB_TOKEN`, so this works whether the GHCR package is public or private.

## License

[Apache-2.0](LICENSE)
