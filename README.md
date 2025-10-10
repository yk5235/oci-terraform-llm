# OCI LLM Deployment with Terraform

This project deploys a scalable LLM (Large Language Model) infrastructure on Oracle Cloud Infrastructure (OCI) using Terraform.

## Architecture

- **Load Balancer**: Distributes traffic across instances
- **Instance Pool**: Auto-scaling compute instances
- **Private Subnet**: Secure backend instances
- **Public Subnet**: Load balancer endpoint
- **Block Storage**: Persistent storage for models
- **LLM Server**: llama-cpp-python server running Llama 3.2 3B

## Prerequisites

- OCI account with API access
- Terraform >= 1.0
- OCI CLI configured
- Hugging Face account (for model downloads)

## Setup

1. **Clone the repository**
```bash
   git clone <your-repo-url>
   cd YK-Test
cp terraform.tfvars.example terraform.tfvars
   # Edit terraform.tfvars with your actual values

# Initialize Terraform
terraform init

# Review the plan
terraform plan

# Deploy infrastructure
terraform apply

# Get the load balancer IP
terraform output load_balancer_public_ip

# Test the API
LB_IP=$(terraform output -raw load_balancer_public_ip)

# Chat completion
curl http://$LB_IP/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "messages": [{"role": "user", "content": "Hello!"}],
    "max_tokens": 100
  }'

model_id = "TheBloke/Mistral-7B-Instruct-v0.2-GGUF"

terraform destroy

ssh opc@<instance-ip>
sudo systemctl status llm-server.service
sudo tail -f /var/log/startup-script.log

oci lb backend-health list \
  --backend-set-name YKDemoBackendSet \
  --load-balancer-id <lb-ocid>

Internet
   |
   v
[Load Balancer] (Public Subnet)
   |
   v
[Instance Pool] (Private Subnet)
   |
   +-- Instance 1 (LLM Server)
   +-- Instance 2 (LLM Server)
   |
   v
[Block Storage] (/data/model)

