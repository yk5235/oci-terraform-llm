# OCI LLM Deployment with Terraform

Deploy a production-ready, auto-scaling LLM (Large Language Model) infrastructure on Oracle Cloud Infrastructure using Terraform. **Supports both CPU and GPU instances!**

[![Terraform](https://img.shields.io/badge/Terraform-≥1.0-purple?logo=terraform)](https://www.terraform.io/)
[![OCI](https://img.shields.io/badge/OCI-Compatible-red?logo=oracle)](https://www.oracle.com/cloud/)
[![License](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

---

## 🚀 Features

- ✅ **CPU & GPU Support** - Deploy on standard CPU or GPU instances
- ✅ **Auto-scaling** - Instance pool with load balancer
- ✅ **Production Ready** - High availability, health checks
- ✅ **Secure** - Private subnet deployment with NAT gateway
- ✅ **Persistent Storage** - Block volumes for model storage
- ✅ **Easy Setup** - One command deployment
- ✅ **llama-cpp-python** - Fast inference server with OpenAI-compatible API

---

## 📋 Quick Links

- **[📚 Full Deployment Instructions](DEPLOYMENT_INSTRUCTIONS.md)** - Comprehensive setup guide
- **[⚡ Quick Start Checklist](QUICK_START.md)** - 5-minute setup guide
- **[🔧 Troubleshooting](#-troubleshooting)** - Common issues and fixes

---

## 🏗️ Architecture

```
Internet
   |
   v
[Load Balancer] (Public Subnet)
   |
   v
[Instance Pool] (Private Subnet)
   |
   +-- Instance 1 (LLM Server on CPU/GPU)
   |   +-- Block Volume (/data/model)
   |   +-- llama-cpp-python server (port 8000)
   |
   +-- Instance 2 (LLM Server on CPU/GPU)
       +-- Block Volume (/data/model)
       +-- llama-cpp-python server (port 8000)
```

### Components
- **VCN** with public and private subnets
- **Load Balancer** for traffic distribution
- **Instance Pool** for auto-scaling
- **NAT Gateway** for secure outbound access
- **Block Volumes** for persistent model storage

---

## ⚡ Quick Start

### Prerequisites
- OCI account with API access
- Terraform >= 1.0
- HuggingFace account (for model downloads)

### Deploy in 3 Steps

```bash
# 1. Configure credentials
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars  # Add your OCI credentials and HF token

# 2. Set deployment mode (CPU is default)
# Edit terraform.tfvars and ensure:
use_gpu = false

# 3. Initialize and deploy
terraform init
terraform apply

# 4. Test the API
LB_IP=$(terraform output -raw load_balancer_public_ip)
curl http://$LB_IP/v1/models
```

**⏱️ Wait 25-30 minutes** for complete setup (CPU) or **45-60 minutes** (GPU)

---

## 💻 CPU vs 🎮 GPU

| Feature | CPU | GPU |
|---------|-----|-----|
| **Deployment** | `use_gpu = false` | `use_gpu = true` |
| **Shape** | VM.Standard.E4.Flex | VM.GPU.A10.1 |
| **Setup Time** | 25-30 mins | 45-60 mins |
| **Tokens/sec** | ~5-10 | ~80-150 |
| **Cost/hour** | ~$0.03 | ~$1.28 |
| **Best For** | Development, testing | Production, high traffic |

### CPU Deployment (Default)
```hcl
# terraform.tfvars
use_gpu = false
shape = "VM.Standard.E4.Flex"
instance_pool_size = 2
```

### GPU Deployment
```hcl
# terraform.tfvars
use_gpu = true
gpu_shape = "VM.GPU.A10.1"
n_gpu_layers = -1
instance_pool_size = 1
```

---

## 🧪 Testing

```bash
# Get load balancer IP
LB_IP=$(terraform output -raw load_balancer_public_ip)

# List available models
curl http://$LB_IP/v1/models

# Chat completion
curl http://$LB_IP/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "messages": [
      {"role": "user", "content": "Hello! Tell me a joke."}
    ],
    "max_tokens": 100
  }'
```

---

## 📁 Project Structure

```
YK-Test/
├── README.md                       # This file
├── DEPLOYMENT_INSTRUCTIONS.md      # Full deployment guide
├── QUICK_START.md                  # Quick reference
├── terraform.tfvars.example        # Configuration template
├── terraform.tfvars                # Your config (gitignored)
├── startup_script.sh.tpl           # CPU startup script
├── startup_script_gpu.sh.tpl       # GPU startup script
├── compute.tf                      # Instance configuration
├── loadbalancer.tf                 # Load balancer setup
├── network.tf                      # VCN and networking
├── variables.tf                    # Variable definitions
├── outputs.tf                      # Output values
└── provider.tf                     # OCI provider config
```

---

## 🔧 Configuration

### Key Variables

Edit `terraform.tfvars` to customize:

```hcl
# Compute Configuration
use_gpu              = false              # true for GPU
instance_pool_size   = 2                  # Number of instances

# CPU Configuration (when use_gpu = false)
shape                = "VM.Standard.E4.Flex"
flex_shape_ocpus     = 1
flex_shape_memory    = 16

# GPU Configuration (when use_gpu = true)
gpu_shape            = "VM.GPU.A10.1"     # NVIDIA A10 (24GB)
n_gpu_layers         = -1                 # -1 = offload all to GPU
cuda_version         = "12.4"
nvidia_driver_version = "550"

# Model Configuration
model_id             = "meta-llama/Llama-3.2-3B-Instruct"
hf_token             = "hf_xxxxx"         # Your HuggingFace token
```

### Available GPU Shapes

| Shape | GPU | VRAM | Notes |
|-------|-----|------|-------|
| VM.GPU.A10.1 | 1x NVIDIA A10 | 24GB | **Recommended** |
| VM.GPU.A10.2 | 2x NVIDIA A10 | 48GB | Large models |
| VM.GPU3.1 | 1x NVIDIA V100 | 16GB | Older, cheaper |

---

## 🔍 Monitoring

### Check Instance Logs

```bash
# SSH to instance (via bastion)
ssh opc@<instance-ip>

# View startup script logs
sudo tail -f /var/log/startup-script.log

# View LLM server logs
sudo tail -f /var/log/llm_server.log

# Check service status
sudo systemctl status llm-server.service
```

### GPU Monitoring

```bash
# Real-time GPU monitoring
watch -n 1 nvidia-smi

# GPU utilization query
nvidia-smi --query-gpu=utilization.gpu,memory.used,memory.total --format=csv
```

### Load Balancer Health

```bash
oci lb backend-health list \
  --backend-set-name YKDemoBackendSet \
  --load-balancer-id <lb-ocid>
```

---

## 🐛 Troubleshooting

### Issue: Instance Pool Hangs

**Symptom**: Terraform stuck at "Creating instance pool..."

**Causes**:
1. Health checks failing (most common)
2. Startup script errors
3. Capacity issues

**Solutions**:
```bash
# Check OCI Console → Compute → Instances for status
# Wait 30 minutes for startup script to complete
# Check logs: sudo tail -f /var/log/startup-script.log
```

### Issue: GPU Quota Error

**Symptom**: `500-InternalError, Out of host capacity`

**Solution**:
- Request GPU quota increase via OCI Support
- Or switch to CPU: `use_gpu = false`

### Issue: API Not Responding

**Symptom**: Load balancer returns 502 Bad Gateway

**Check**:
```bash
# Verify instances are running
oci compute instance list --compartment-id <compartment-ocid>

# Check backend health
oci lb backend-health list --backend-set-name YKDemoBackendSet --load-balancer-id <lb-ocid>

# SSH and check service
sudo systemctl status llm-server.service
```

**See [DEPLOYMENT_INSTRUCTIONS.md](DEPLOYMENT_INSTRUCTIONS.md) for more troubleshooting**

---

## 🧹 Cleanup

```bash
# Destroy all resources
terraform destroy

# Confirm when prompted (type 'yes')
```

⚠️ **Warning**: This deletes everything including models!

---

## 💰 Cost Estimation

| Component | CPU (2 instances) | GPU (1 instance) |
|-----------|------------------|------------------|
| Compute | ~$0.06/hr | ~$1.28/hr |
| Block Storage (100GB) | ~$0.01/hr | ~$0.005/hr |
| Load Balancer | ~$0.02/hr | ~$0.02/hr |
| Networking | ~$0.01/hr | ~$0.01/hr |
| **Total/hour** | **~$0.10** | **~$1.31** |
| **Total/day** | **~$2.40** | **~$31.44** |
| **Total/month** | **~$72** | **~$943** |

*Approximate costs, check OCI pricing for your region*

---

## 🔐 Security

### Best Practices

1. **Never commit credentials**
   ```bash
   # Ensure .gitignore includes:
   terraform.tfvars
   *.pem
   .terraform/
   ```

2. **Rotate tokens regularly**
   - HuggingFace tokens
   - OCI API keys

3. **Use private subnet**
   - Instances are not directly accessible
   - Access via load balancer only

4. **Enable monitoring**
   - OCI Monitoring
   - Log Analytics

---

## 📊 Performance Benchmarks

### Llama 3.2 3B Instruct

| Configuration | Tokens/sec | First Token | Concurrent Users |
|---------------|-----------|-------------|------------------|
| CPU (1 OCPU) | ~5-10 | ~2-3s | 1-2 |
| CPU (4 OCPU) | ~20-30 | ~1-2s | 5-10 |
| GPU (A10) | ~80-150 | ~0.3-0.5s | 20-50 |

*Benchmarks with 100-token responses, results may vary*

---

## 🎯 Use Cases

### CPU Deployment
- ✅ Development and testing
- ✅ Low-traffic applications
- ✅ Proof of concepts
- ✅ Internal tools
- ✅ Cost-sensitive deployments

### GPU Deployment
- ✅ Production applications
- ✅ High-traffic services
- ✅ Real-time inference
- ✅ Large model serving
- ✅ Low-latency requirements

---

## 🚀 Next Steps

After successful deployment:

1. **Configure SSL/HTTPS** for production
2. **Set up auto-scaling policies** based on metrics
3. **Implement rate limiting** for API protection
4. **Add monitoring dashboards** (Grafana)
5. **Configure backup strategies** for models
6. **Optimize instance sizing** based on load

---

## 📚 Documentation

- **[Full Deployment Guide](DEPLOYMENT_INSTRUCTIONS.md)** - Complete setup instructions
- **[Quick Start](QUICK_START.md)** - Fast reference guide
- [OCI Documentation](https://docs.oracle.com/en-us/iaas/Content/home.htm)
- [Terraform OCI Provider](https://registry.terraform.io/providers/oracle/oci/latest/docs)
- [llama-cpp-python](https://github.com/abetlen/llama-cpp-python)

---

## 🤝 Contributing

Contributions welcome! Please:
1. Fork the repository
2. Create a feature branch
3. Submit a pull request

---

## 📄 License

This project is licensed under the MIT License - see [LICENSE](LICENSE) file for details.

---

## 🆘 Support

- **Issues**: Open a GitHub issue
- **Questions**: Check [DEPLOYMENT_INSTRUCTIONS.md](DEPLOYMENT_INSTRUCTIONS.md)
- **OCI Support**: Contact OCI support for infrastructure issues

---

## ⭐ Acknowledgments

- [llama-cpp-python](https://github.com/abetlen/llama-cpp-python) by Andrei Betlen
- [Meta Llama](https://huggingface.co/meta-llama) models
- Oracle Cloud Infrastructure

---

**Built with ❤️ for the AI community**

**Happy deploying! 🎉**