#!/bin/bash -ex
################################################################################
# OCI LLM Server GPU Startup Script
# 
# Purpose: Automated deployment of llama-cpp-python server with CUDA support
# Model: Llama models with GPU acceleration
# 
# Variables injected by Terraform:
#   - ${hf_token}: HuggingFace API token
#   - ${model_id}: Model identifier
#   - ${n_gpu_layers}: Number of layers to offload to GPU
#   - ${cuda_version}: CUDA version to install
#   - ${nvidia_driver_version}: NVIDIA driver version to install
#
# Logs: /var/log/startup-script.log
################################################################################

# Redirect all output to log file
exec > >(tee /var/log/startup-script.log | logger -t user-data -s 2>/dev/console) 2>&1

# Exit immediately if any command fails
set -e

################################################################################
# HELPER FUNCTIONS
################################################################################

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $$1"
}

error_exit() {
    log "ERROR: $$1"
    exit 1
}

################################################################################
# CONFIGURATION VARIABLES
################################################################################

DEVICE="/dev/sdb"
MOUNT_POINT="/data"
MODEL_DIR="/data/model"
OPC_PATH_PREFIX="/home/opc/.local/bin"
N_GPU_LAYERS="${n_gpu_layers}"
CUDA_VERSION="${cuda_version}"
NVIDIA_DRIVER_VERSION="${nvidia_driver_version}"

################################################################################
# STARTUP
################################################################################

log "=== LLM GPU Server Deployment Started ==="
log "Hostname: $$(hostname)"
log "OS Version: $$(cat /etc/oracle-release)"
log "Date: $$(date)"

################################################################################
# PHASE 1: FIREWALL CONFIGURATION
################################################################################

log "--- Phase 1: Firewall Configuration ---"

log "Stopping and disabling firewalld..."
systemctl stop firewalld || log "WARNING: firewalld was not running"
systemctl disable firewalld || log "WARNING: firewalld was already disabled"
systemctl mask firewalld || log "WARNING: firewalld already masked"

log "Installing and enabling iptables-services..."
yum install -y iptables-services || error_exit "Failed to install iptables-services"
systemctl enable iptables || error_exit "Failed to enable iptables"

log "Opening port 8000 for LLM server..."
iptables -I INPUT 1 -p tcp --dport 8000 -j ACCEPT || error_exit "Failed to add iptables rule"
service iptables save || error_exit "Failed to save iptables rules"

log "Verifying iptables configuration..."
iptables -L INPUT -n -v | grep 8000 || error_exit "Port 8000 not found in iptables"

log "Firewall configured successfully"

################################################################################
# PHASE 2: BLOCK VOLUME SETUP
################################################################################

log "--- Phase 2: Block Volume Setup ---"

MAX_WAIT=300
WAIT_COUNT=0
log "Waiting for block volume device: $$DEVICE"

while [ ! -b "$$DEVICE" ]; do
  if [ $$WAIT_COUNT -ge $$MAX_WAIT ]; then
    error_exit "Timeout: Device $$DEVICE not found after $$MAX_WAIT seconds"
  fi
  log "Waiting... ($$WAIT_COUNT/$$MAX_WAIT seconds)"
  sleep 5
  WAIT_COUNT=$$((WAIT_COUNT + 5))
done

log "Device $$DEVICE found. Creating XFS filesystem..."
mkfs.xfs -f $$DEVICE || error_exit "Failed to create XFS filesystem"

log "Creating mount point: $$MOUNT_POINT"
mkdir -p $$MOUNT_POINT || error_exit "Failed to create mount point"

log "Mounting $$DEVICE to $$MOUNT_POINT"
mount $$DEVICE $$MOUNT_POINT || error_exit "Failed to mount device"

log "Adding to /etc/fstab for persistent mounting..."
echo "$$DEVICE $$MOUNT_POINT xfs defaults,nofail 0 2" >> /etc/fstab

log "Setting ownership to opc:opc..."
chown -R opc:opc $$MOUNT_POINT || error_exit "Failed to set ownership"

log "Verifying mount..."
df -h $$MOUNT_POINT || error_exit "Mount verification failed"

log "Block volume setup complete"

################################################################################
# PHASE 3: NVIDIA DRIVER INSTALLATION
################################################################################

log "--- Phase 3: NVIDIA Driver Installation ---"

log "Installing EPEL repository..."
yum install -y epel-release || error_exit "Failed to install EPEL"

log "Installing kernel headers and development tools..."
yum install -y kernel-devel-$$(uname -r) kernel-headers-$$(uname -r) || \
    error_exit "Failed to install kernel headers"

log "Installing DKMS..."
yum install -y dkms || error_exit "Failed to install DKMS"

log "Adding NVIDIA CUDA repository..."
yum-config-manager --add-repo https://developer.download.nvidia.com/compute/cuda/repos/rhel8/x86_64/cuda-rhel8.repo || \
    error_exit "Failed to add CUDA repository"

log "Installing NVIDIA driver (version $$NVIDIA_DRIVER_VERSION)..."
yum install -y nvidia-driver-$$NVIDIA_DRIVER_VERSION nvidia-driver-cuda-$$NVIDIA_DRIVER_VERSION || \
    error_exit "Failed to install NVIDIA driver"

log "Verifying NVIDIA driver installation..."
if ! modinfo nvidia > /dev/null 2>&1; then
    log "Loading NVIDIA kernel module..."
    modprobe nvidia || error_exit "Failed to load NVIDIA module"
fi

log "NVIDIA driver installed successfully"

################################################################################
# PHASE 4: CUDA TOOLKIT INSTALLATION
################################################################################

log "--- Phase 4: CUDA Toolkit Installation ---"

log "Installing CUDA Toolkit $$CUDA_VERSION..."
yum install -y cuda-toolkit-$$(echo $$CUDA_VERSION | tr '.' '-') || \
    error_exit "Failed to install CUDA toolkit"

log "Setting up CUDA environment variables..."
cat >> /etc/profile.d/cuda.sh << 'CUDAEOF'
export PATH=/usr/local/cuda/bin:$$PATH
export LD_LIBRARY_PATH=/usr/local/cuda/lib64:$$LD_LIBRARY_PATH
export CUDA_HOME=/usr/local/cuda
CUDAEOF

source /etc/profile.d/cuda.sh

log "Verifying CUDA installation..."
if [ -f /usr/local/cuda/bin/nvcc ]; then
    /usr/local/cuda/bin/nvcc --version || log "WARNING: nvcc verification failed"
else
    error_exit "CUDA compiler not found"
fi

log "CUDA Toolkit installed successfully"

################################################################################
# PHASE 5: GPU VERIFICATION
################################################################################

log "--- Phase 5: GPU Verification ---"

log "Checking for NVIDIA GPU..."
if command -v nvidia-smi &> /dev/null; then
    log "GPU Information:"
    nvidia-smi || log "WARNING: nvidia-smi execution failed"
    
    GPU_COUNT=$$(nvidia-smi --query-gpu=name --format=csv,noheader | wc -l)
    log "Detected $$GPU_COUNT GPU(s)"
    
    if [ "$$GPU_COUNT" -eq 0 ]; then
        error_exit "No GPUs detected"
    fi
else
    error_exit "nvidia-smi not found - driver installation may have failed"
fi

log "GPU verification complete"

################################################################################
# PHASE 6: SYSTEM DEPENDENCIES
################################################################################

log "--- Phase 6: System Dependencies Installation ---"

log "Updating system packages..."
yum update -y || log "WARNING: yum update completed with warnings"

log "Installing: python3.11, git, gcc-toolset-12, development tools..."
yum install -y python3.11 python3.11-pip python3.11-devel git gcc-toolset-12 \
    gcc-toolset-12-gcc-c++ make cmake3 curl wget || \
    error_exit "Failed to install system packages"

log "Verifying Python 3.11 installation..."
python3.11 --version || error_exit "Python 3.11 not found"

log "System dependencies installed successfully"

################################################################################
# PHASE 7: PYTHON ENVIRONMENT SETUP WITH CUDA
################################################################################

log "--- Phase 7: Python Environment Setup with CUDA ---"

log "Upgrading pip for user 'opc'..."
sudo -u opc python3.11 -m pip install --upgrade pip --user || \
    error_exit "Failed to upgrade pip"

log "Installing huggingface-hub..."
sudo -u opc python3.11 -m pip install --user huggingface-hub || \
    error_exit "Failed to install huggingface-hub"

log "Verifying huggingface-cli installation..."
if sudo -u opc bash -c "PATH=$$OPC_PATH_PREFIX:\$$PATH command -v huggingface-cli" > /dev/null 2>&1; then
    log "huggingface-cli found in PATH"
else
    error_exit "huggingface-cli not found after installation"
fi

log "Installing llama-cpp-python with CUDA support..."
log "NOTE: This compilation takes 15-25 minutes with CUDA"

export CUDA_HOME=/usr/local/cuda
export PATH=/usr/local/cuda/bin:$$PATH
export LD_LIBRARY_PATH=/usr/local/cuda/lib64:$$LD_LIBRARY_PATH

source /opt/rh/gcc-toolset-12/enable

log "Compiling llama-cpp-python with CUDA support..."
sudo -u opc env \
    PATH=/usr/local/cuda/bin:/opt/rh/gcc-toolset-12/root/usr/bin:$$PATH \
    LD_LIBRARY_PATH=/usr/local/cuda/lib64:$$LD_LIBRARY_PATH \
    CUDA_HOME=/usr/local/cuda \
    CMAKE_ARGS="-DLLAMA_CUDA=on" \
    FORCE_CMAKE=1 \
    python3.11 -m pip install --user --force-reinstall --no-cache-dir "llama-cpp-python[server]" || \
    error_exit "Failed to install llama-cpp-python with CUDA"

log "Verifying llama-cpp-python installation..."
sudo -u opc python3.11 -c "import llama_cpp; print(f'Version: {llama_cpp.__version__}')" || \
    error_exit "llama-cpp-python verification failed"

sudo -u opc python3.11 -c "from llama_cpp import llama_supports_gpu_offload; print(f'CUDA Support: {llama_supports_gpu_offload()}')" || \
    log "WARNING: Could not verify CUDA support"

log "Python environment with CUDA setup complete"

################################################################################
# PHASE 8: HUGGING FACE AUTHENTICATION
################################################################################

log "--- Phase 8: HuggingFace Authentication ---"

log "Logging in to HuggingFace CLI..."
sudo -u opc bash -c "export PATH=$$OPC_PATH_PREFIX:\$$PATH && huggingface-cli login --token '${hf_token}'" || \
    error_exit "Failed to login to HuggingFace"

log "HuggingFace authentication successful"

################################################################################
# PHASE 9: MODEL DOWNLOAD
################################################################################

log "--- Phase 9: Model Download ---"

log "Creating model directory: $$MODEL_DIR"
sudo -u opc mkdir -p "$$MODEL_DIR" || error_exit "Failed to create model directory"

log "Model ID: ${model_id}"
MODEL_BASENAME=$$(basename "${model_id}")
log "Model basename: $$MODEL_BASENAME"

if [[ "${model_id}" == *"Llama-3.2"* ]] || [[ "${model_id}" == *"llama-3.2"* ]]; then
    log "Detected Llama 3.2 - using bartowski's GGUF repository"
    REPO_ID="bartowski/$$MODEL_BASENAME-GGUF"
    FILENAME="$$MODEL_BASENAME-Q5_K_M.gguf"
else
    log "Using TheBloke's GGUF repository"
    REPO_ID="TheBloke/$$MODEL_BASENAME-GGUF"
    FILENAME="$$MODEL_BASENAME.Q5_K_M.gguf"
fi

MODEL_PATH="$$MODEL_DIR/$$FILENAME"

log "Repository: $$REPO_ID"
log "Filename: $$FILENAME (Higher quality for GPU)"
log "Target path: $$MODEL_PATH"

log "Starting model download (may take 15-30 minutes)..."
DOWNLOAD_START=$$(date +%s)

if ! timeout 7200 sudo -u opc bash -c "export PATH=$$OPC_PATH_PREFIX:\$$PATH && \
    huggingface-cli download '$$REPO_ID' '$$FILENAME' \
    --local-dir '$$MODEL_DIR' \
    --local-dir-use-symlinks False" 2>&1 | tee /var/log/model_download.log; then
    
    log "Primary download failed. Attempting alternatives..."
    
    for QUANT in "Q4_K_M" "Q6_K" "Q8_0"; do
        log "Attempting quantization: $$QUANT"
        FILENAME="$$MODEL_BASENAME-$$QUANT.gguf"
        MODEL_PATH="$$MODEL_DIR/$$FILENAME"
        
        if timeout 7200 sudo -u opc bash -c "export PATH=$$OPC_PATH_PREFIX:\$$PATH && \
            huggingface-cli download '$$REPO_ID' '$$FILENAME' \
            --local-dir '$$MODEL_DIR' \
            --local-dir-use-symlinks False" 2>/dev/null; then
            log "Successfully downloaded with quantization: $$QUANT"
            break
        fi
    done
    
    [ -f "$$MODEL_PATH" ] || error_exit "Could not find compatible GGUF model"
fi

DOWNLOAD_END=$$(date +%s)
DOWNLOAD_TIME=$$((DOWNLOAD_END - DOWNLOAD_START))
log "Model download completed in $$DOWNLOAD_TIME seconds"

if sudo -u opc [ -f "$$MODEL_PATH" ]; then
    MODEL_SIZE=$$(sudo -u opc du -h "$$MODEL_PATH" | cut -f1)
    log "SUCCESS: Model verified at $$MODEL_PATH (Size: $$MODEL_SIZE)"
else
    error_exit "Model file not found at $$MODEL_PATH"
fi

################################################################################
# PHASE 10: SYSTEMD SERVICE SETUP WITH GPU
################################################################################

log "--- Phase 10: Systemd Service Configuration (GPU-Enabled) ---"

log "Creating systemd service file with GPU support..."
cat > /etc/systemd/system/llm-server.service << SERVICEEOF
[Unit]
Description=LLM Server using llama-cpp-python with CUDA
After=network.target
Documentation=https://github.com/abetlen/llama-cpp-python

[Service]
Type=simple
User=opc
Group=opc
WorkingDirectory=/home/opc
Environment="PATH=$$OPC_PATH_PREFIX:/usr/local/cuda/bin:/usr/local/bin:/usr/bin:/bin"
Environment="LD_LIBRARY_PATH=/usr/local/cuda/lib64"
Environment="CUDA_VISIBLE_DEVICES=0"
ExecStart=/usr/bin/python3.11 -m llama_cpp.server --model $$MODEL_PATH --host 0.0.0.0 --port 8000 --n_gpu_layers $$N_GPU_LAYERS --n_ctx 4096
Restart=always
RestartSec=10
StandardOutput=append:/var/log/llm_server.log
StandardError=append:/var/log/llm_server_error.log

[Install]
WantedBy=multi-user.target
SERVICEEOF

log "Setting service file permissions..."
chmod 644 /etc/systemd/system/llm-server.service

log "Reloading systemd daemon..."
systemctl daemon-reload || error_exit "Failed to reload systemd"

log "Enabling LLM server service..."
systemctl enable llm-server.service || error_exit "Failed to enable service"

log "Starting LLM server service..."
systemctl start llm-server.service || error_exit "Failed to start service"

log "Systemd service configured and started"

################################################################################
# PHASE 11: HEALTH CHECK
################################################################################

log "--- Phase 11: Health Check ---"

HEALTH_CHECK_MAX_ATTEMPTS=40
HEALTH_CHECK_ATTEMPT=0
SERVER_HEALTHY=false

log "Waiting for GPU server to respond (max 80 seconds)..."

while [ $$HEALTH_CHECK_ATTEMPT -lt $$HEALTH_CHECK_MAX_ATTEMPTS ]; do
    if curl -s http://localhost:8000/v1/models 2>&1 | grep -q "object"; then
        log "SUCCESS: Server is responding correctly"
        SERVER_HEALTHY=true
        break
    fi
    
    HEALTH_CHECK_ATTEMPT=$$((HEALTH_CHECK_ATTEMPT + 1))
    log "Health check attempt $$HEALTH_CHECK_ATTEMPT/$$HEALTH_CHECK_MAX_ATTEMPTS..."
    sleep 2
done

if [ "$$SERVER_HEALTHY" = false ]; then
    log "WARNING: Server did not respond to health checks"
    log "Checking server status..."
    systemctl status llm-server.service --no-pager || true
    
    if systemctl is-active --quiet llm-server.service; then
        log "Server process is running..."
        if ss -tulpn | grep -q ":8000"; then
            log "Server is listening on port 8000"
            log "Server may still be loading model to GPU. Continuing anyway..."
            SERVER_HEALTHY=true
        fi
    fi
    
    if [ "$$SERVER_HEALTHY" = false ]; then
        log "Last 50 lines of server log:"
        tail -n 50 /var/log/llm_server.log || true
        log "Last 50 lines of error log:"
        tail -n 50 /var/log/llm_server_error.log || true
        error_exit "LLM server failed to start properly"
    fi
fi

################################################################################
# PHASE 12: FINAL VERIFICATION
################################################################################

log "--- Phase 12: Final Verification ---"

log "GPU Status:"
nvidia-smi --query-gpu=index,name,temperature.gpu,utilization.gpu,memory.used,memory.total --format=csv

log "Service status:"
systemctl status llm-server.service --no-pager || true

log "Listening ports:"
ss -tulpn | grep :8000 || log "WARNING: Port 8000 not visible"

log "Firewall status:"
log "  - firewalld: $$(systemctl is-active firewalld || echo 'inactive')"
log "  - iptables port 8000: $$(iptables -L INPUT -n -v | grep -c 8000 || echo '0') rule(s)"

log "Disk usage:"
df -h $$MOUNT_POINT

log "Model information:"
log "  - Path: $$MODEL_PATH"
log "  - Size: $$MODEL_SIZE"
log "  - GPU Layers: $$N_GPU_LAYERS"

################################################################################
# COMPLETION
################################################################################

log "=== LLM GPU Server Deployment Complete ==="
log "Server is ready at: http://$$(hostname -I | awk '{print $$1}'):8000"
log ""
log "GPU Configuration:"
log "  - Layers offloaded to GPU: $$N_GPU_LAYERS"
log "  - CUDA Version: $$CUDA_VERSION"
log "  - NVIDIA Driver: $$NVIDIA_DRIVER_VERSION"
log ""
log "Useful commands:"
log "  - View logs: journalctl -u llm-server.service -f"
log "  - Service status: systemctl status llm-server.service"
log "  - Server logs: tail -f /var/log/llm_server.log"
log "  - GPU monitoring: watch -n 1 nvidia-smi"
log "  - Test API: curl http://localhost:8000/v1/models"

echo "$$(date '+%Y-%m-%d %H:%M:%S') - GPU Deployment completed successfully" > /var/log/startup-complete.flag

exit 0