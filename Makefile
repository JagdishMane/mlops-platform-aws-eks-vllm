# mlops-platform-aws-eks-vllm: ephemeral cloud workflow.
# Run from WSL2, macOS or Linux (needs bash, terraform >= 1.10, aws cli v2, kubectl, helm).
#
#   make bootstrap BUDGET_EMAIL=you@example.com   # once: state bucket + budget alerts
#   make up                                       # network -> eks -> addons
#   make gpu-on / make gpu-off                    # scale the spot GPU pool 1 <-> 0
#   make down                                     # addons -> eks -> network, then leftover check

SHELL         := /usr/bin/env bash
.SHELLFLAGS   := -eu -o pipefail -c
.DEFAULT_GOAL := help

ENV          ?= dev
REGION       ?= $(shell sed -n 's/^region *= *"\(.*\)"/\1/p' infra/env/$(ENV).tfvars)
PROJECT      ?= $(shell sed -n 's/^project *= *"\(.*\)"/\1/p' infra/env/$(ENV).tfvars)
CLUSTER      ?= $(PROJECT)-$(ENV)
GPU_NODES    ?= 1
BUDGET_EMAIL ?=

TF           ?= terraform
INFRA        := infra
BACKEND      := $(abspath $(INFRA)/backend.hcl)
VARFILE      := $(abspath $(INFRA)/env/$(ENV).tfvars)
LAYERS_UP    := network eks addons
LAYERS_DOWN  := addons eks network

export TF_VAR_state_bucket = $(shell [ -f $(BACKEND) ] && sed -n 's/^bucket *= *"\(.*\)"/\1/p' $(BACKEND))
export AWS_REGION = $(REGION)

##@ Help
.PHONY: help
help: ## Show this help
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z0-9_-]+:.*##/ {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2} /^##@/ {printf "\n\033[1m%s\033[0m\n", substr($$0, 5)}' $(MAKEFILE_LIST)

##@ One-time setup
.PHONY: check-tools check-tools-all bootstrap check-backend
check-tools: ## Check workstation tools and versions (WSL2, Docker, terraform, kubectl, ...)
	./scripts/check-prereqs.sh

check-tools-all: ## Same, plus later-phase tools (velero, psql, mc, k6, Python packages)
	./scripts/check-prereqs.sh --all

bootstrap: ## Create the S3 state bucket and AWS Budgets alerts (BUDGET_EMAIL=...)
	cd $(INFRA)/bootstrap && $(TF) init -input=false && \
	  $(TF) apply -var="region=$(REGION)" -var="budget_alert_email=$(BUDGET_EMAIL)"
	cd $(INFRA)/bootstrap && $(TF) output -raw backend_hcl > $(BACKEND)
	@echo "Wrote $(BACKEND)"

check-backend:
	@[ -f $(BACKEND) ] || { echo "Missing $(BACKEND). Run 'make bootstrap' first."; exit 1; }

##@ Per layer (LAYER=network|eks|addons)
.PHONY: init plan apply destroy
init: check-backend ## terraform init for LAYER
	cd $(INFRA)/live/$(LAYER) && $(TF) init -input=false -reconfigure \
	  -backend-config=$(BACKEND) -backend-config="key=layers/$(LAYER)/terraform.tfstate"

plan: init ## terraform plan for LAYER
	cd $(INFRA)/live/$(LAYER) && $(TF) plan -var-file=$(VARFILE)

apply: init ## terraform apply for LAYER
	cd $(INFRA)/live/$(LAYER) && $(TF) apply -var-file=$(VARFILE) $(TF_ARGS)

destroy: init ## terraform destroy for LAYER
	cd $(INFRA)/live/$(LAYER) && $(TF) destroy -var-file=$(VARFILE) $(TF_ARGS)

##@ Whole platform
.PHONY: up down down-keep-network
up: check-backend ## Create network -> eks -> addons (GPU pool stays at 0)
	@start=$$(date +%s); \
	for l in $(LAYERS_UP); do $(MAKE) --no-print-directory apply LAYER=$$l TF_ARGS=-auto-approve; done; \
	$(MAKE) --no-print-directory kubeconfig; \
	echo "Platform up in $$(( ($$(date +%s) - start) / 60 )) min. GPU pool is at 0: run 'make gpu-on' when you need it."

down: check-backend ## Destroy addons -> eks -> network, then look for leftovers
	@read -r -p "Destroy $(CLUSTER) in $(REGION)? [y/N] " ok; [ "$$ok" = y ]
	@for l in $(LAYERS_DOWN); do $(MAKE) --no-print-directory destroy LAYER=$$l TF_ARGS=-auto-approve; done
	@$(MAKE) --no-print-directory leftovers

down-keep-network: check-backend ## Destroy addons and eks only (keeps VPC + NAT, about $$1/day)
	@for l in addons eks; do $(MAKE) --no-print-directory destroy LAYER=$$l TF_ARGS=-auto-approve; done

##@ Day to day
.PHONY: kubeconfig gpu-on gpu-off status leftovers
kubeconfig: ## Point kubectl at the cluster
	aws eks update-kubeconfig --region $(REGION) --name $(CLUSTER) --alias $(CLUSTER)

gpu-on: ## Scale the spot GPU node group to GPU_NODES (default 1)
	./scripts/gpu-scale.sh $(CLUSTER) $(REGION) $(GPU_NODES)

gpu-off: ## Scale the GPU node group to 0
	./scripts/gpu-scale.sh $(CLUSTER) $(REGION) 0

status: ## Nodes, GPU capacity and add-on pods
	kubectl get nodes -L platform.mlops/node-role,node.kubernetes.io/instance-type,eks.amazonaws.com/capacityType
	@echo; kubectl get nodes -o custom-columns='NODE:.metadata.name,GPUS:.status.allocatable.nvidia\.com/gpu'
	@echo; kubectl get pods -n gpu-operator -o wide
	@echo; kubectl get gateway -A

leftovers: ## List billable resources that outlive a destroy (LBs, EBS, EIPs, NAT, snapshots)
	./scripts/find-leftovers.sh $(REGION) $(CLUSTER)

##@ Quality
.PHONY: fmt validate lint
fmt: ## terraform fmt -recursive
	$(TF) fmt -recursive $(INFRA)

validate: ## terraform validate every root and module (no backend, no AWS calls)
	@for d in $(INFRA)/bootstrap $(INFRA)/live/* $(INFRA)/modules/*; do \
	  ls $$d/*.tf >/dev/null 2>&1 || continue; \
	  echo "== $$d"; (cd $$d && $(TF) init -backend=false -input=false >/dev/null && $(TF) validate); \
	done

lint: ## tflint every root and module
	tflint --init --config=$(abspath .tflint.hcl)
	tflint --recursive --config=$(abspath .tflint.hcl)

##@ Local (kind, no cloud cost)
.PHONY: kind-up kind-down
kind-up: ## Create a local kind cluster with a tainted fake "gpu" node to practise scheduling
	kind create cluster --name mlops-local --config local/kind/cluster.yaml

kind-down: ## Delete the local kind cluster
	kind delete cluster --name mlops-local
