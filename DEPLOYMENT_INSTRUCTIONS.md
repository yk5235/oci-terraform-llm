# OCI LLM Deployment Instructions

This Terraform project deploys a scalable LLM (Large Language Model) infrastructure on Oracle Cloud Infrastructure (OCI) with support for both **CPU** and **GPU** instances.

---

## 📋 Prerequisites

### Required:
- OCI account with appropriate permissions
- OCI CLI configured (optional, for verification)
- Terraform >= 1.0 installed
- OCI API key (private key file)
- HuggingFace account and token (for model downloads)

### Permissions Required:
- **CPU deployment**: Standard compute instance creation
- **GPU deployment**: GPU instance creation permissions (may need quota increase)

---

## 🚀 Quick Start

### 1. Clone and Configure

```bash
# Clone the repository
git clone <repository-url>
cd YK-Test

# Copy the example configuration
cp terraform.tfvars.example terraform.tfvars

# Edit with your credentials
nano terraform.tfvars
```

### 2. Configure `terraform.tfvars`

Edit the file with your actual values:

```hcl
# OCI Provider Configuration
tenancy_ocid         = "ocid1.tenancy.oc1..aaaaaaaa..."
user_ocid            = "ocid1.user.oc1..aaaaaaaa..."
fingerprint          = "xx:xx:xx:xx:xx:xx:xx:xx"
private_key_path     = "/path/to/your/oci_api_key.pem"
region               = "ap-singapore-1"
compartment_ocid     = "ocid1.compartment.oc1..aaaaaaaa..."

# HuggingFace Configuration
hf_token             = "hf_xxxxxxxxxxxxxxxxxxxxx"

# Model Configuration (optional - defaults to Llama 3.2 3B)
# model_id           = "meta-llama/Llama-3.2-3B-Instruct"
```

### 3. Initialize Terraform

```bash
terraform init
```

---

## 💻 CPU Deployment (Default)

### Configuration

In `terraform.tfvars`, ensure:

```hcl
use_gpu              = false
shape                = "VM.Standard.E4.Flex"
flex_shape_ocpus     = 1
flex_shape_memory    = 16
instance_pool_size   = 2
```

### Deploy

```bash
# Review the plan
terraform plan

# Deploy infrastructure
terraform apply
```

### Expected Deployment Time
- Infrastructure: 5-10 minutes
- Instance startup + model download: 15-20 minutes
- **Total: ~25-30 minutes**

---

## 🎮 GPU Deployment

### Prerequisites
⚠️ **Important**: Ensure you have GPU quota/permissions before attempting GPU deployment!

### Configuration

In `terraform.tfvars`, change to:

```hcl
use_gpu              = true
gpu_shape            = "VM.GPU.A10.1"        # 1x NVIDIA A10 (24GB VRAM)
n_gpu_layers         = -1                     # -1 = offload all layers to GPU
instance_pool_size   = 1                      # Start with 1 (GPU instances are expensive!)

# Optional: customize CUDA/driver versions
# cuda_version       = "12.4"                 # Default
# nvidia_driver_version = "550"               # Default
```

### Available GPU Shapes

| Shape | GPUs | VRAM | Use Case | Cost/Hour* |
|-------|------|------|----------|-----------|
| VM.GPU.A10.1 | 1x NVIDIA A10 | 24GB | Recommended | ~$1.28 |
| VM.GPU.A10.2 | 2x NVIDIA A10 | 48GB | Large models | ~$2.56 |
| VM.GPU3.1 | 1x NVIDIA V100 | 16GB | Older/cheaper | ~$0.90 |

*Approximate costs - check OCI pricing

### Deploy

```bash
# Review the plan
terraform plan

# Deploy GPU infrastructure
terraform apply
```

### Expected Deployment Time
- Infrastructure: 5-10 minutes
- NVIDIA driver + CUDA installation: 10-15 minutes
- llama-cpp-python compilation with CUDA: 15-25 minutes
- Model download: 10-20 minutes
- **Total: ~45-60 minutes**

---

## 🧪 Testing the Deployment

### 1. Get Load Balancer IP

```bash
# Get the public IP
terraform output load_balancer_public_ip
```

### 2. Test the API

```bash
# Set the IP
LB_IP=$(terraform output -raw load_balancer_public_ip)

# Check available models
curl http://$LB_IP/v1/models

# Test chat completion
curl http://$LB_IP/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "messages": [
      {"role": "user", "content": "Hello! Tell me a joke."}
    ],
    "max_tokens": 100,
    "temperature": 0.7
  }'
```

### 3. Expected Response

```json
{
  "id": "chatcmpl-...",
  "object": "chat.completion",
  "created": 1234567890,
  "model": "meta-llama/Llama-3.2-3B-Instruct",
  "choices": [
    {
      "index": 0,
      "message": {
        "role": "assistant",
        "content": "Why did the programmer quit his job?..."
      },
      "finish_reason": "stop"
    }
  ]
}
```

---

## 🔍 Monitoring & Troubleshooting

### Check Instance Status

```bash
# Via OCI CLI
oci compute instance list \
  --compartment-id $(terraform output -raw compartment_ocid) \
  --lifecycle-state RUNNING

# Or via OCI Console:
# Compute → Instances
```

### Access Instance Logs

#### Option 1: Via SSH (if bastion configured)
```bash
ssh opc@<instance-ip>

# View startup script logs
sudo tail -f /var/log/startup-script.log

# View LLM server logs
sudo tail -f /var/log/llm_server.log

# Check service status
sudo systemctl status llm-server.service
```

#### Option 2: Via OCI Console
- Go to: Compute → Instances → [Instance Name] → More Actions → Get Instance Console Connection

### Common Issues

#### Issue 1: Health Check Failing
```bash
# Check load balancer health
oci lb backend-health list \
  --backend-set-name YKDemoBackendSet \
  --load-balancer-id <lb-ocid>

# Solution: Wait 20-30 minutes for startup script to complete
```

#### Issue 2: GPU Quota Exceeded
```
Error: 500-InternalError, Out of host capacity
```
**Solution**: 
- Request GPU quota increase via OCI support
- Or switch to CPU: `use_gpu = false`

#### Issue 3: Model Download Timeout
```bash
# Check model download progress
ssh opc@<instance-ip>
sudo tail -f /var/log/model_download.log
```

### GPU-Specific Monitoring

For GPU deployments:

```bash
# SSH to instance
ssh opc@<instance-ip>

# Monitor GPU usage
watch -n 1 nvidia-smi

# Check GPU utilization
nvidia-smi --query-gpu=utilization.gpu,memory.used,memory.total --format=csv
```

---

## 📊 Performance Comparison

| Metric | CPU (E4.Flex 1 OCPU) | GPU (A10) | Improvement |
|--------|---------------------|-----------|-------------|
| **Tokens/sec** | ~5-10 | ~80-150 | **10-15x faster** |
| **First token latency** | ~2-3s | ~0.3-0.5s | **5-6x faster** |
| **Cost/hour** | $0.03 | $1.28 | 43x more expensive |
| **Best for** | Development, low traffic | Production, high traffic | - |

---

## 🧹 Cleanup

### Destroy Everything

```bash
# Destroy all resources
terraform destroy

# Confirm when prompted
```

⚠️ **Note**: This will delete all resources including:
- Instance pool and instances
- Load balancer
- VCN and subnets
- Block volumes (models will be deleted!)

---

## 🔐 Security Best Practices

### 1. Protect Credentials

```bash
# Ensure terraform.tfvars is in .gitignore
echo "terraform.tfvars" >> .gitignore

# Never commit credentials
git add .gitignore
git commit -m "Add .gitignore"
```

### 2. Rotate Tokens

If you ever commit credentials:
- Rotate HuggingFace token: https://huggingface.co/settings/tokens
- Regenerate OCI API keys: OCI Console → Identity → Users → API Keys

---

## 📝 Configuration Reference

### Key Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `use_gpu` | `false` | Enable GPU instances |
| `gpu_shape` | `VM.GPU.A10.1` | GPU instance shape |
| `n_gpu_layers` | `-1` | GPU layers (-1 = all) |
| `shape` | `VM.Standard.E4.Flex` | CPU instance shape |
| `flex_shape_ocpus` | `1` | CPU cores |
| `flex_shape_memory` | `16` | RAM in GB |
| `instance_pool_size` | `2` | Number of instances |
| `model_id` | `meta-llama/Llama-3.2-3B-Instruct` | Model to download |

### Model Quantization

- **CPU**: Uses Q4_K_M (~2GB) - Smaller, faster loading
- **GPU**: Uses Q5_K_M (~3GB) - Higher quality

---

## 🎯 Architecture Overview

```
Internet
   |
   v
[Load Balancer] (Public Subnet)
   |
   v
[Instance Pool] (Private Subnet)
   |
   +-- Instance 1 (LLM Server)
   |   +-- Block Volume (/data/model)
   |   +-- llama-cpp-python server (port 8000)
   |
   +-- Instance 2 (LLM Server)
       +-- Block Volume (/data/model)
       +-- llama-cpp-python server (port 8000)
```

### Components:
- **VCN**: Virtual Cloud Network (10.0.0.0/16)
- **Public Subnet**: Load balancer (10.0.1.0/24)
- **Private Subnet**: Compute instances (10.0.2.0/24)
- **NAT Gateway**: Outbound internet for private subnet
- **Service Gateway**: Access to OCI services
- **Load Balancer**: Distributes traffic, health checks
- **Instance Pool**: Auto-scaling compute instances
- **Block Volumes**: Persistent model storage (50GB each)

---

## 🆘 Support

### Getting Help

1. **Check logs**: `/var/log/startup-script.log`
2. **Service status**: `systemctl status llm-server.service`
3. **Test locally**: `curl http://localhost:8000/v1/models`
4. **Review Terraform**: `terraform show`

### Useful Commands

```bash
# Show current state
terraform show

# List all resources
terraform state list

# Get outputs
terraform output

# Refresh state
terraform refresh

# Validate configuration
terraform validate

# Format code
terraform fmt
```

---

## 🚀 Next Steps

After successful deployment:

1. **Test API endpoints** thoroughly
2. **Monitor performance** (tokens/sec, latency)
3. **Adjust instance pool size** based on traffic
4. **Consider auto-scaling** for production
5. **Set up monitoring** (OCI Monitoring, Grafana)
6. **Configure SSL/HTTPS** for production use
7. **Implement rate limiting** if needed

---

## 📚 Additional Resources

- [OCI Documentation](https://docs.oracle.com/en-us/iaas/Content/home.htm)
- [Terraform OCI Provider](https://registry.terraform.io/providers/oracle/oci/latest/docs)
- [llama-cpp-python](https://github.com/abetlen/llama-cpp-python)
- [HuggingFace Models](https://huggingface.co/models)

---

**Questions?** Open an issue or contact the infrastructure team.

**Happy deploying! 🎉**