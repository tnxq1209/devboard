# Security Model and Operational Controls

## 1. Scope

DevBoard incorporates security checks into CI and uses AWS IAM, GitHub OIDC, Kubernetes RBAC, image scanning, SBOM generation, image signing and external secret synchronization.

These controls reduce specific risks but do not constitute a formal security audit or compliance certification.

## 2. Identity and access

### GitHub Actions to AWS

The post-deployment workflow uses GitHub Actions OIDC to assume an AWS IAM role. This avoids storing long-lived AWS access keys in GitHub repository secrets.

The IAM trust policy should restrict:
- The GitHub organization/repository.
- The expected branch or protected deployment environment.
- The expected workflow identity where practical.
- The minimum AWS permissions required.

### Kubernetes verifier RBAC

The repository includes verifier RBAC resources and an EKS access entry for a GitHub Actions IAM role. The post-deployment workflow checks that the verifier can read required resources while being denied selected write operations such as patching application Deployments.

This is an example of least-privilege access. Review the actual Role, RoleBinding, access entry and workflow checks together when changing permissions.

### Workload AWS identity

The project uses EKS workload identity integrations for selected controllers/operators. External Secrets Operator obtains permission to read only the configured `devboard/*` Secrets Manager resources through its IAM policy. Other components should have their own narrowly scoped IAM permissions.

## 3. Secret management

The intended secret flow is:

```mermaid
flowchart LR
  SM[AWS Secrets Manager] --> ESO[External Secrets Operator]
  ESO --> K8S[Kubernetes Secret]
  K8S --> POD[Application Pod]
```

The repository includes:
- A ClusterSecretStore for AWS Secrets Manager.
- ExternalSecret resources for PostgreSQL and Cloudflare-related credentials.
- Terraform IAM role and policy for the operator.

Do not:
- Commit `.env` files with real credentials.
- Put secrets in Docker build arguments or image layers.
- Print decoded Kubernetes Secret values in CI logs.
- Store AWS access keys in source code.
- expose dashboard admin credentials in public documentation.

The `.env.example` values are local demonstration defaults and must not be reused as production credentials.

## 4. Container security

The project uses:
- Multi-stage builds for the frontend and Go backend.
- A Distroless non-root Go runtime.
- An Nginx runtime for the frontend.
- A slim Python base image for the AI service.
- Hadolint for Dockerfile linting.
- Trivy for OS/library vulnerability scanning.
- SBOM generation in CycloneDX format.
- Cosign keyless signing of image digests.

A successful scan is time-bound to the database and scanner version used. It does not prove an image is vulnerability-free.

## 5. Image provenance and integrity

The image build workflow captures registry digests and signs them with Cosign. The manifest-update workflow verifies the signature against the expected GitHub Actions certificate identity and GitHub OIDC issuer before writing digest references into Git.

This improves traceability and makes deployment references content-addressed.

## 6. Network controls

- EKS worker nodes are placed in private subnets.
- The EKS API endpoint supports public and private access; public access is restricted through a CIDR allow-list.
- Public and private subnet tags support load-balancer discovery.
- Cloudflare DNS and Gateway API resources form the external application path.

Review the CIDR allow-list whenever the CI runner or administrator network changes. Avoid using `0.0.0.0/0` for the EKS API endpoint unless there is a deliberate, temporary and controlled reason.

## 7. CI security scans and limitations

The repository configures:
- Gitleaks for secret detection.
- npm audit, govulncheck and pip-audit for dependency findings.
- SonarQube analysis.
- Hadolint for Dockerfiles.
- Trivy for image vulnerabilities and Terraform configuration.
- Checkov for Terraform configuration.
- OWASP ZAP baseline scanning after deployment through the reusable `dast.yml` workflow.

Important workflow behavior in the uploaded repository snapshot:
- Checkov uses `soft_fail: true`.
- The Terraform Trivy job has `continue-on-error: true`.
- The ZAP action uses `fail_action: false`.
- Some quality/lint steps use `continue-on-error`.

Consequently, not every reported security finding blocks the pipeline. If you want strict enforcement, change the workflow behavior deliberately and document the resulting policy.

## 8. Recommended hardening before production use

- Replace all demo credentials and rotate any credentials that may have been exposed.
- Protect `master` with branch protection and required checks.
- Pin third-party GitHub Actions to full commit SHAs where appropriate.
- Restrict GitHub OIDC trust policies to exact repository/workflow identities.
- Enable and review AWS CloudTrail and relevant audit logs.
- Define backup, restore and retention policies for PostgreSQL and persistent volumes.
- Review Kubernetes Pod security contexts, capabilities, filesystem permissions and resource limits.
- Add network policies if the cluster/network model requires them.
- Define alert routing and incident response procedures.
- Review public ingress, TLS, DNS and WAF/rate-limiting requirements.
- Establish a patch and vulnerability remediation cadence.
