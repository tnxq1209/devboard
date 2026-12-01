# Contributing and Change Workflow

## 1. Development principles

- Keep application changes isolated by service where possible.
- Update tests when behavior changes.
- Keep secrets out of source code, image layers, logs and committed configuration.
- Prefer immutable image digests for Kubernetes deployment references.
- Let Argo CD own resources configured through GitOps.
- Review Terraform plans before applying infrastructure changes.

## 2. Local development

Create a local environment file:

```bash
cp .env.example .env
```

Start the Compose stack:

```bash
docker compose config
docker compose up --build
```

The checked-in Compose configuration currently includes the frontend, backend and PostgreSQL. The AI service has its own Dockerfile and Kubernetes manifests; it is not included in the Compose file in this repository snapshot.

## 3. Tests and quality checks

Run checks relevant to the changed service:

```bash
# Frontend
cd frontend
npm ci
npm test
npm run lint

# Go backend
cd backend
go test ./...
go vet ./...

# Python AI service
cd ai-service
pip install -r requirements.txt pytest ruff
python -m pytest
ruff check .
```

Terraform checks should be run separately in each Terraform configuration directory:

```bash
terraform -chdir=terraform fmt -check
terraform -chdir=terraform validate

terraform -chdir=terraform/addons fmt -check
terraform -chdir=terraform/addons validate
```

## 4. Kubernetes and GitOps changes

- Update the manifest in Git.
- Check namespace, selectors, ports, probes, resource limits and security context.
- Check whether the resource is owned by an Argo CD Application or ApplicationSet.
- Avoid applying the same resource through both Argo CD and a separate imperative workflow.
- Confirm the Argo CD Application source path and target revision.

## 5. Pull request checklist

- [ ] Tests pass for changed services.
- [ ] Lint/format checks pass.
- [ ] No credentials or secret values are committed.
- [ ] Dockerfile and dependency changes are reviewed.
- [ ] Kubernetes image references are immutable and correct.
- [ ] Terraform plans contain only intended changes.
- [ ] GitOps ownership is unambiguous.
- [ ] Documentation is updated.
- [ ] Destructive operations and data-loss risks are called out.
