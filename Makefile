MINIKUBE_PROFILE  ?= idp
IMAGE_NAME        ?= simple-idp
IMAGE_TAG         ?= latest
NAMESPACE         ?= idp
AWS_REGION        ?= eu-central-1

.PHONY: help
help:
	@echo ""
	@echo "Simple IDP — Makefile targets"
	@echo ""
	@echo "  setup          Install dependencies and start minikube"
	@echo "  build          Build the Backstage Docker image (into minikube)"
	@echo "  deploy         Apply all k8s manifests"
	@echo "  open           Open Backstage in browser"
	@echo "  logs           Tail Backstage pod logs"
	@echo "  restart        Rollout restart the Backstage deployment"
	@echo "  teardown       Delete the k8s namespace"
	@echo "  minikube-stop  Stop minikube"
	@echo "  clean          Stop minikube and remove profile"
	@echo ""

.PHONY: setup
setup:
	@echo ">>> Starting minikube (profile: $(MINIKUBE_PROFILE))..."
	minikube start --profile=$(MINIKUBE_PROFILE) --cpus=4 --memory=4096 --driver=docker
	@echo ">>> Installing yarn dependencies..."
	cd backstage && yarn install
	@echo ""
	@echo "Setup complete. Next: edit k8s/secret.yaml with your AWS credentials, then run: make build && make deploy"

.PHONY: build
build:
	@echo ">>> Building Docker image into minikube (no registry needed)..."
	eval $$(minikube -p $(MINIKUBE_PROFILE) docker-env) && \
	docker build -t $(IMAGE_NAME):$(IMAGE_TAG) -f Dockerfile .
	@echo ">>> Image built: $(IMAGE_NAME):$(IMAGE_TAG)"

.PHONY: deploy
deploy:
	@echo ">>> Applying Kubernetes manifests..."
	kubectl apply -f k8s/namespace.yaml
	kubectl apply -f k8s/secret.yaml
	kubectl apply -f k8s/configmap.yaml
	kubectl apply -f k8s/service.yaml
	kubectl apply -f k8s/deployment.yaml
	@echo ""
	@echo ">>> Waiting for rollout..."
	kubectl rollout status deployment/backstage -n $(NAMESPACE) --timeout=120s
	@echo ""
	@echo ">>> Backstage is up. Run: make open"

.PHONY: open
open:
	@echo ">>> Opening Backstage..."
	minikube service backstage --profile=$(MINIKUBE_PROFILE) --namespace=$(NAMESPACE) --url | xargs open

.PHONY: logs
logs:
	kubectl logs -f deployment/backstage -n $(NAMESPACE)

.PHONY: restart
restart:
	kubectl rollout restart deployment/backstage -n $(NAMESPACE)

.PHONY: teardown
teardown:
	kubectl delete namespace $(NAMESPACE) --ignore-not-found

.PHONY: minikube-stop
minikube-stop:
	minikube stop --profile=$(MINIKUBE_PROFILE)

.PHONY: clean
clean: teardown
	minikube delete --profile=$(MINIKUBE_PROFILE)

.PHONY: set-credentials
set-credentials:
	@echo "Usage:"
	@echo "  kubectl create secret generic aws-credentials -n idp \\"
	@echo "    --from-literal=AWS_ACCESS_KEY_ID=<your-key> \\"
	@echo "    --from-literal=AWS_SECRET_ACCESS_KEY=<your-secret> \\"
	@echo "    --from-literal=AWS_DEFAULT_REGION=$(AWS_REGION) \\"
	@echo "    --from-literal=TERRAFORM_STATE_BUCKET=<your-state-bucket> \\"
	@echo "    --dry-run=client -o yaml | kubectl apply -f -"

.PHONY: dev
dev:
	@echo ">>> Starting Backstage locally (no minikube)..."
	cd backstage && yarn dev
