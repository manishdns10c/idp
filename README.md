# Simple IDP

A minimal Internal Developer Portal running on minikube. Lets developers self-provision AWS S3 buckets via a Backstage UI form — Terraform runs directly inside the pod.

See [ARCHITECTURE.md](./ARCHITECTURE.md) for a detailed explanation of how everything works.

## Architecture

```
Browser → Backstage Frontend → Backstage Backend → Terraform (subprocess) → AWS S3
```

When a developer fills in the Create form, Backstage runs a custom scaffolder action that copies the Terraform module into a temp workspace, writes the form inputs as tfvars, and runs `terraform init → plan → apply` as a subprocess inside the pod. Live logs stream back to the browser. See [ARCHITECTURE.md](./ARCHITECTURE.md) for the full breakdown.

## Prerequisites

| Tool | Version | Install |
|------|---------|---------|
| minikube | ≥ 1.32 | https://minikube.sigs.k8s.io/docs/start |
| kubectl | ≥ 1.28 | https://kubernetes.io/docs/tasks/tools |
| Docker | ≥ 24 | https://docs.docker.com/get-docker |
| Node.js | 18 or 20 | https://nodejs.org |
| Yarn | ≥ 1.22 | `npm install -g yarn` |
| Terraform | ≥ 1.5 | https://developer.hashicorp.com/terraform/install |
| AWS CLI | ≥ 2 | https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html |

## Setup

### 1. Pre-create the Terraform state bucket

```bash
aws s3 mb s3://my-tf-state-bucket --region us-east-1
aws s3api put-bucket-versioning \
  --bucket my-tf-state-bucket \
  --versioning-configuration Status=Enabled
```

### 2. Fill in AWS credentials

Edit `k8s/secret.yaml` — replace the four `REPLACE_ME` values:

```yaml
stringData:
  AWS_ACCESS_KEY_ID: "AKIAIOSFODNN7EXAMPLE"
  AWS_SECRET_ACCESS_KEY: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"
  AWS_DEFAULT_REGION: "us-east-1"
  TERRAFORM_STATE_BUCKET: "my-tf-state-bucket"
```

> `k8s/secret.yaml` is gitignored — safe to fill in locally.

Alternatively, use `make set-credentials` to see the `kubectl` command to create the secret directly without editing the file.

### 3. Start minikube and build

```bash
make setup    # starts minikube, installs yarn deps
make build    # builds Docker image into minikube's Docker daemon
make deploy   # applies all k8s manifests, waits for rollout
make open     # opens Backstage in your browser
```

### 4. Provision an S3 bucket

1. Open Backstage in the browser
2. Click **Create...** in the sidebar
3. Select **AWS S3 Bucket**
4. Fill in bucket name, environment, owner
5. Click **Create** — watch the live Terraform logs stream in the UI
6. Done — your bucket is in AWS

## Project Structure

```
idp/
├── backstage/
│   ├── packages/
│   │   ├── app/                        # React frontend
│   │   └── backend/                    # Node.js backend
│   ├── plugins/
│   │   └── scaffolder-backend-module-terraform/
│   │       └── src/actions/terraformS3.ts   # The custom action
│   ├── app-config.yaml                 # Local config
│   └── app-config.production.yaml      # K8s config (env var substitution)
├── terraform/
│   └── modules/s3-bucket/              # Terraform module (main.tf, variables.tf, bucket.tf, outputs.tf)
├── templates/
│   └── s3-bucket/template.yaml         # Backstage Software Template
├── k8s/
│   ├── namespace.yaml
│   ├── configmap.yaml
│   ├── secret.yaml                     # gitignored — fill in locally
│   ├── deployment.yaml
│   └── service.yaml
├── Dockerfile
├── Makefile
└── README.md
```

## Local Development (no minikube)

```bash
make dev
```

Runs the Backstage app and backend with hot-reload. Backstage UI at http://localhost:3000, backend at http://localhost:7007.

For local dev, set these env vars before running:

```bash
export AWS_ACCESS_KEY_ID=...
export AWS_SECRET_ACCESS_KEY=...
export AWS_DEFAULT_REGION=us-east-1
export TERRAFORM_STATE_BUCKET=my-tf-state-bucket
```

## How the Custom Action Works

`plugins/scaffolder-backend-module-terraform/src/actions/terraformS3.ts`

1. Developer submits the form → Scaffolder backend receives task
2. Custom action `terraform:s3:create` is invoked
3. Copies the Terraform module into a temp workspace
4. Writes `terraform.tfvars.json` with form inputs
5. Writes `backend.hcl` pointing to the S3 state bucket
6. Runs `terraform init` → `terraform plan` → `terraform apply`
7. Reads `terraform output -json` → passes `bucketArn` and `bucketName` back to the UI

The Terraform module (`terraform/modules/s3-bucket/`) creates an S3 bucket with:
- AES256 server-side encryption
- Public access fully blocked
- Configurable versioning
- Standard tags (Name, Environment, Owner, ManagedBy=backstage-idp)

## Makefile Targets

| Target | Description |
|--------|-------------|
| `make setup` | Start minikube, install yarn deps |
| `make build` | Build Docker image into minikube |
| `make deploy` | Apply k8s manifests + wait for rollout |
| `make open` | Open Backstage in browser |
| `make logs` | Tail pod logs |
| `make restart` | Rolling restart of the deployment |
| `make teardown` | Delete the `idp` namespace |
| `make clean` | Full teardown + delete minikube profile |
| `make dev` | Run locally without minikube |
| `make set-credentials` | Print kubectl command for creating the secret |
