# Shared settings for every layer (passed by the Makefile with -var-file).
# Layer-specific overrides go in infra/live/<layer>/terraform.tfvars (gitignored).
region      = "us-east-1"
project     = "mlops"
environment = "dev"

# Restrict the public EKS API endpoint to your IP: curl -s https://checkip.amazonaws.com
# api_allowed_cidrs = ["203.0.113.10/32"]
