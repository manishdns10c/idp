# Architecture

## Overview

```
Browser → Backstage Frontend → Backstage Backend → Terraform (subprocess) → AWS S3
```

A developer fills in a form in the Backstage UI. The Backstage Scaffolder backend receives the submission, runs a custom action that executes Terraform as a subprocess inside the pod, and streams the logs live back to the browser. The bucket is created directly in AWS.

---

## Components

### 1. Frontend — React SPA

The UI is a standard Backstage frontend (`backstage/packages/app/`). The **Create** page is powered by the Scaffolder plugin, which reads Software Templates and renders them as multi-step forms.

The template for S3 buckets lives in `templates/s3-bucket/template.yaml`. It defines:
- The form fields (`bucketName`, `environment`, `owner`, `versioning`)
- The steps to execute on submission
- What to display in the output screen after completion

### 2. Backend — Node.js

`backstage/packages/backend/` is the Backstage backend. It hosts several plugin APIs:

| API | Purpose |
|-----|---------|
| `/api/scaffolder` | Receives Create form submissions, runs template steps |
| `/api/catalog` | Stores and serves the software catalog |
| `/api/auth` | Handles authentication (guest in this setup) |

The backend runs as a single Node.js process inside the pod.

### 3. Custom Scaffolder Action — `terraform:s3:create`

`backstage/plugins/scaffolder-backend-module-terraform/src/actions/terraformS3.ts`

This is the core of the IDP. When the Scaffolder executes the template, it calls this action with the form inputs. The action:

1. Reads Terraform config from `app-config` (`stateBucket`, `stateRegion`, `awsRegion`)
2. Copies the Terraform module from `/app/terraform/modules/s3-bucket/` into a temporary workspace directory
3. Writes `terraform.tfvars.json` with the form inputs
4. Writes `backend.hcl` pointing to the S3 remote state bucket
5. Spawns `terraform init` — downloads the AWS provider
6. Spawns `terraform plan` — generates the execution plan
7. Spawns `terraform apply` — creates the bucket in AWS
8. Spawns `terraform output -json` — reads back `bucket_arn` and `bucket_name`
9. Returns those values to the Scaffolder, which displays them in the UI

All subprocess stdout/stderr is piped through `ctx.logger.info()`, which streams live to the browser via SSE on `/api/scaffolder/v2/tasks/{id}/eventstream`.

### 4. Terraform Module

`terraform/modules/s3-bucket/`

A standard Terraform module that creates an S3 bucket with:
- AES256 server-side encryption
- Public access fully blocked
- Configurable versioning
- Tags: `Name`, `Environment`, `Owner`, `ManagedBy=backstage-idp`

Remote state is stored in a separate S3 bucket (`TERRAFORM_STATE_BUCKET`) so Terraform can track what it has created across runs.

### 5. Kubernetes Setup

Everything runs in the `idp` namespace on minikube.

| Resource | File | Purpose |
|----------|------|---------|
| `Deployment` | `k8s/deployment.yaml` | Runs the Backstage Node.js process |
| `ConfigMap` | `k8s/configmap.yaml` | Mounts `app-config.production.yaml` into the pod |
| `Secret` | `k8s/secret.yaml` | Injects AWS credentials as environment variables |
| `Service` | `k8s/service.yaml` | Exposes the pod on NodePort 30007 |
| `Namespace` | `k8s/namespace.yaml` | Isolates everything in the `idp` namespace |

The pod is accessed via `kubectl port-forward svc/backstage 7007:7007 -n idp`.

### 6. Docker Image

The `Dockerfile` bundles everything into a single image:
- Node.js 20 base
- Terraform binary (downloaded at build time)
- Backstage backend bundle (`packages/backend/dist/bundle.tar.gz`)
- Backstage frontend assets (served by the backend)
- Terraform modules (`terraform/modules/`)
- Software templates (`templates/`)

This means no external dependencies at runtime — the pod is self-contained.

---

## Request Flow: Provisioning a Bucket

```
1. Developer fills in the form and clicks Create
         ↓
2. POST /api/scaffolder/v2/tasks
   { bucketName, environment, owner, versioning }
         ↓
3. Scaffolder creates a task, executes template steps
         ↓
4. terraform:s3:create action handler runs:
   - copies TF module → /tmp/workspace/{taskId}/terraform/
   - writes terraform.tfvars.json
   - writes backend.hcl
         ↓
5. terraform init   (downloads AWS provider ~30s)
         ↓
6. terraform plan   (calculates what will be created)
         ↓
7. terraform apply  (creates the S3 bucket in AWS)
         ↓
8. terraform output (reads bucket_arn, bucket_name)
         ↓
9. UI displays: Bucket Name, Bucket ARN, link to AWS Console
```

Logs from steps 5–7 stream live to the browser as they happen.

---

## Configuration

Runtime config is split across two files:

**`backstage/app-config.yaml`** — base config (local dev defaults)

**`backstage/app-config.production.yaml`** — production overrides, mounted via ConfigMap. Uses `${ENV_VAR}` substitution for secrets injected by Kubernetes.

Key config values:

| Key | Source | Purpose |
|-----|--------|---------|
| `terraform.stateBucket` | `TERRAFORM_STATE_BUCKET` env var | S3 bucket for Terraform remote state |
| `terraform.stateRegion` | hardcoded in configmap | Region for the state bucket |
| `terraform.awsRegion` | hardcoded in configmap | Region where buckets are created |
| `backend.baseUrl` | `BACKSTAGE_BASE_URL` env var | Used for auth and API routing |

---

## Design Decisions

**Terraform runs inside the pod** rather than triggering an external pipeline. This keeps the setup simple — no CI/CD integration required. The tradeoff is that the pod needs AWS credentials and the Terraform binary embedded in the image.

**Long-lived IAM credentials** are stored in a Kubernetes Secret. For production use, this should be replaced with IAM Roles for Service Accounts (IRSA) or a secrets manager integration.

**Guest auth** is enabled with `dangerouslyAllowOutsideDevelopment: true`. This is appropriate for a local minikube demo but must not be used in production.

**Single pod, no persistence** — the Backstage catalog and SQLite database live only in the pod's memory. Restarting the pod resets the catalog. For production, wire Backstage to a PostgreSQL database.
