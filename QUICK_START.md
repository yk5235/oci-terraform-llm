# Quick Start Checklist

## ⚡ CPU Deployment (5 Steps)

```bash
# 1. Configure credentials
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars  # Add your OCI credentials and HF token

# 2. Set CPU mode
# Edit terraform.tfvars and set:
use_gpu = false

# 3. Initialize and deploy
terraform init
terraform apply

# 4. Get load balancer IP
terraform output load_balancer_public_ip

# 5. Test (wait 25-30 mins after apply)
curl http://<LB_IP>/v1/models
```

---

## 🎮 GPU Deployment (6 Steps)

```bash
# 1. Configure credentials
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars  # Add your OCI credentials and HF token

# 2. Enable GPU mode
# In terraform.tfvars, change:
use_gpu = true
gpu_shape = "VM.GPU.A10.1"
n_gpu_layers = -1
instance_pool_size = 1  # Start with 1 GPU instance

# 3. Check GPU quota (IMPORTANT!)
oci limits value list \
  --compartment-id <your-compartment-ocid> \
  --service-name compute \
  --query "data[?contains(name, 'gpu')]"

# 4. Initialize and deploy
terraform init
terraform apply

# 5. Get load balancer IP
terraform output load_balancer_public_ip

# 6. Test (wait 45-60 mins after apply)
curl http://<LB_IP>/v1/models
```

---

## 🧪 Quick Test

```bash
LB_IP=$(terraform output -raw load_balancer_public_ip)

curl http://$LB_IP/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "messages": [{"role": "user", "content": "Say hello!"}],
    "max_tokens": 50
  }'
```

---

## 🔍 Troubleshooting

| Issue | Quick Fix |
|-------|-----------|
| Health check failing | Wait 30 mins, check `/var/log/startup-script.log` |
| GPU quota error | Request quota increase or use `use_gpu=false` |
| Stuck at instance pool | Press Ctrl+C, check OCI Console → Instances |
| Can't connect to LB | Check security lists, verify port 80 open |

---

## 📁 Key Files

| File | Purpose |
|------|---------|
| `terraform.tfvars` | **Your credentials** (keep secret!) |
| `startup_script.sh.tpl` | CPU startup script |
| `startup_script_gpu.sh.tpl` | GPU startup script |
| `compute.tf` | Instance configuration |
| `variables.tf` | Variable definitions |
| `outputs.tf` | Output values |

---

## 🧹 Cleanup

```bash
terraform destroy  # Delete everything
```

---

## 💰 Cost Estimates

| Configuration | Cost/Hour | Cost/Day | Best For |
|--------------|-----------|----------|----------|
| 1x CPU (E4.Flex 1 OCPU) | $0.03 | $0.72 | Testing/Dev |
| 2x CPU (E4.Flex 1 OCPU) | $0.06 | $1.44 | Production (low traffic) |
| 1x GPU (A10) | $1.28 | $30.72 | Production (high traffic) |

*Excludes storage, networking, load balancer costs

---

## ⏱️ Deployment Timeline

### CPU Deployment
- Terraform apply: 5-10 mins
- System updates: 5 mins
- Python/deps install: 5 mins
- Model download: 10-15 mins
- **Total: ~25-30 mins**

### GPU Deployment
- Terraform apply: 5-10 mins
- NVIDIA driver install: 10-15 mins
- CUDA install: 5 mins
- llama-cpp compile: 15-25 mins
- Model download: 10-20 mins
- **Total: ~45-60 mins**

---

## ✅ Success Indicators

You'll know it's working when:
- ✅ `terraform apply` completes without errors
- ✅ Load balancer IP is accessible
- ✅ `curl http://<LB_IP>/v1/models` returns JSON
- ✅ Chat completions return responses
- ✅ (GPU) `nvidia-smi` shows GPU utilization when processing requests

---

**See DEPLOYMENT_INSTRUCTIONS.md for full documentation**