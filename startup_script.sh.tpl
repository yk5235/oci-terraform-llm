#!/bin/bash -ex
# Startup script for Oracle Linux 8 instance
# This script is run by cloud-init on the first boot of the instance.
# It prepares the system as 'root' and then executes application setup as the 'opc' user.
exec > >(tee /var/log/startup-script.log | logger -t user-data -s 2>/dev/console) 2>&1

# Exit on any error
set -e

# Function to log messages with timestamps
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

# Function to handle errors
error_exit() {
    log "ERROR: $1"
    exit 1
}

log "=== STARTUP SCRIPT BEGIN ==="
log "Running on: $(hostname)"
log "Oracle Linux Version: $(cat /etc/oracle-release)"

# --- STAGE 1: SYSTEM SETUP (as root) ---

log "--- Phase 1: Block Volume Setup ---"
DEVICE="/dev/sdb"
MOUNT_POINT="/data"
MAX_WAIT=300  # Maximum wait time in seconds (5 minutes)
WAIT_COUNT=0

while [ ! -b "$DEVICE" ]; do
  if [ $WAIT_COUNT -ge $MAX_WAIT ]; then
    error_exit "Timeout waiting for device $DEVICE after $MAX_WAIT seconds"
  fi
  log "Waiting for device $DEVICE... ($WAIT_COUNT/$MAX_WAIT seconds)"
  sleep 5
  WAIT_COUNT=$((WAIT_COUNT + 5))
done

log "Device $DEVICE found. Creating filesystem..."
mkfs.xfs -f $DEVICE || error_exit "Failed to create XFS filesystem on $DEVICE"

log "Creating mount point and mounting volume..."
mkdir -p $MOUNT_POINT || error_exit "Failed to create mount point $MOUNT_POINT"
mount $DEVICE $MOUNT_POINT || error_exit "Failed to mount $DEVICE to $MOUNT_POINT"

log "Adding entry to /etc/fstab for persistent mounting..."
echo "$DEVICE $MOUNT_POINT xfs defaults,nofail 0 2" | tee -a /etc/fstab

log "Setting ownership to opc:opc..."
chown -R opc:opc $MOUNT_POINT || error_exit "Failed to change ownership of $MOUNT_POINT"

log "Block volume setup complete. Verifying mount..."
df -h $MOUNT_POINT || error_exit "Mount verification failed"

log "--- Phase 2: Firewall Configuration ---"
log "Disabling firewalld (Oracle Linux 8 default) and using iptables instead..."
systemctl stop firewalld || log "firewalld was not running"
systemctl disable firewalld || log "firewalld was already disabled"
systemctl mask firewalld || log "firewalld already masked"

log "Installing and enabling iptables-services..."
yum install -y iptables-services || error_exit "Failed to install iptables-services"
systemctl enable iptables || error_exit "Failed to enable iptables service"

log "Configuring iptables: Opening port 8000 for application traffic..."
iptables -I INPUT 1 -p tcp --dport 8000 -j ACCEPT || error_exit "Failed to add iptables rule"
service iptables save || error_exit "Failed to save iptables rules"

log "Verifying iptables configuration..."
iptables -L INPUT -n -v | grep 8000 || error_exit "Port 8000 not found in iptables rules"

log "Firewall configuration complete."

log "--- Phase 3: System Dependency Installation ---"
log "Updating system packages (this may take several minutes)..."
yum update -y || log "WARNING: yum update completed with warnings"

log "Installing required packages: python3.11, git, gcc-toolset-12, curl..."
yum install -y python3.11 python3.11-pip git gcc-toolset-12 curl || error_exit "Failed to install required packages"

log "Verifying Python installation..."
python3.11 --version || error_exit "Python 3.11 installation verification failed"

# --- STAGE 2: APPLICATION SETUP (as opc) ---

log "--- Phase 4: Application Setup (as 'opc' user) ---"

# Define compiler paths and arguments
CC_PATH=/opt/rh/gcc-toolset-12/root/usr/bin/gcc
CXX_PATH=/opt/rh/gcc-toolset-12/root/usr/bin/g++
CMAKE_ARGS="-DCMAKE_SHARED_LINKER_FLAGS=-lstdc++fs"
OPC_PATH_PREFIX="/home/opc/.local/bin"

log "Verifying compiler installation..."
if [ ! -f "$CC_PATH" ]; then
    error_exit "GCC compiler not found at $CC_PATH"
fi

log "Upgrading pip for the 'opc' user..."
sudo -u opc python3.11 -m pip install --upgrade pip --user || error_exit "Failed to upgrade pip"

log "Installing huggingface-hub (includes CLI)..."
sudo -u opc python3.11 -m pip install --user huggingface-hub || error_exit "Failed to install huggingface-hub"

log "Verifying huggingface-cli installation..."
if sudo -u opc bash -c "PATH=$OPC_PATH_PREFIX:\$PATH command -v huggingface-cli" > /dev/null 2>&1; then
    log "huggingface-cli found in PATH"
else
    error_exit "huggingface-cli not found after installation"
fi

log "Installing llama-cpp-python with server support (this may take 10-15 minutes)..."
sudo -u opc env CC=$CC_PATH CXX=$CXX_PATH CMAKE_ARGS="$CMAKE_ARGS" \
    python3.11 -m pip install --user "llama-cpp-python[server]" || error_exit "Failed to install llama-cpp-python"

log "Verifying llama-cpp-python installation..."
sudo -u opc python3.11 -c "import llama_cpp; print(f'llama-cpp-python version: {llama_cpp.__version__}')" || \
    error_exit "llama-cpp-python installation verification failed"

log "--- Phase 5: Hugging Face Setup ---"
log "Logging in to Hugging Face CLI..."

# Use bash -c to ensure PATH is properly set for the opc user
sudo -u opc bash -c "export PATH=$OPC_PATH_PREFIX:\$PATH && huggingface-cli login --token '${hf_token}'" || \
    error_exit "Failed to login to Hugging Face"

log "Hugging Face login successful."

log "--- Phase 6: Model Download ---"
MODEL_DIR="/data/model"
log "Creating model directory at $MODEL_DIR..."
sudo -u opc mkdir -p "$MODEL_DIR" || error_exit "Failed to create model directory"

log "Preparing to download LLM model: ${model_id}"
MODEL_BASENAME=$(basename "${model_id}")

# Determine the correct repository and filename based on the model
# For newer models like Llama 3.2, they might be available as-is or need conversion
# For older models, TheBloke provides pre-quantized GGUF versions

log "Checking if model is a Llama 3.2 variant..."
if [[ "${model_id}" == *"Llama-3.2"* ]] || [[ "${model_id}" == *"llama-3.2"* ]]; then
    log "Detected Llama 3.2 model - using bartowski's GGUF conversions"
    REPO_ID="bartowski/$MODEL_BASENAME-GGUF"
    FILENAME="$MODEL_BASENAME-Q4_K_M.gguf"
else
    log "Using TheBloke's pre-quantized GGUF repository"
    REPO_ID="TheBloke/$MODEL_BASENAME-GGUF"
    FILENAME="$MODEL_BASENAME.Q4_K_M.gguf"
fi

MODEL_PATH="$MODEL_DIR/$FILENAME"

log "=== Download Parameters ==="
log "Repo ID:      $REPO_ID"
log "Filename:     $FILENAME"
log "Target Path:  $MODEL_PATH"
log "==========================="

log "Starting model download (this may take 15-30 minutes depending on model size)..."
DOWNLOAD_START=$(date +%s)

# Try the download with error handling
if ! timeout 7200 sudo -u opc bash -c "export PATH=$OPC_PATH_PREFIX:\$PATH && \
    huggingface-cli download '$REPO_ID' '$FILENAME' \
    --local-dir '$MODEL_DIR' \
    --local-dir-use-symlinks False" 2>&1 | tee /var/log/model_download.log; then
    
    log "Primary download failed. Checking error..."
    
    # If it's a 404, try alternative sources
    if grep -q "404" /var/log/model_download.log || grep -q "Repository Not Found" /var/log/model_download.log; then
        log "Repository not found. Trying alternative GGUF sources..."
        
        # Try bartowski if we haven't already
        if [[ "$REPO_ID" != bartowski/* ]]; then
            log "Trying bartowski's GGUF conversions..."
            REPO_ID="bartowski/$MODEL_BASENAME-GGUF"
            FILENAME="$MODEL_BASENAME-Q4_K_M.gguf"
            MODEL_PATH="$MODEL_DIR/$FILENAME"
            
            timeout 7200 sudo -u opc bash -c "export PATH=$OPC_PATH_PREFIX:\$PATH && \
                huggingface-cli download '$REPO_ID' '$FILENAME' \
                --local-dir '$MODEL_DIR' \
                --local-dir-use-symlinks False" || error_exit "Failed to download from bartowski repository"
        else
            # Try with different quantization levels
            log "Trying different quantization levels..."
            for QUANT in "Q4_K_M" "Q5_K_M" "Q4_0" "Q8_0"; do
                log "Attempting with quantization: $QUANT"
                FILENAME="$MODEL_BASENAME-$QUANT.gguf"
                MODEL_PATH="$MODEL_DIR/$FILENAME"
                
                if timeout 7200 sudo -u opc bash -c "export PATH=$OPC_PATH_PREFIX:\$PATH && \
                    huggingface-cli download '$REPO_ID' '$FILENAME' \
                    --local-dir '$MODEL_DIR' \
                    --local-dir-use-symlinks False" 2>/dev/null; then
                    log "Successfully downloaded with quantization: $QUANT"
                    break
                fi
            done
            
            # If all failed, error out
            if [ ! -f "$MODEL_PATH" ]; then
                error_exit "Could not find compatible GGUF model. Please check model_id variable or use a different model."
            fi
        fi
    else
        error_exit "Model download failed for unknown reason. Check /var/log/model_download.log"
    fi
fi

DOWNLOAD_END=$(date +%s)
DOWNLOAD_TIME=$((DOWNLOAD_END - DOWNLOAD_START))
log "Model download completed in $DOWNLOAD_TIME seconds"

# Verification step
if sudo -u opc [ -f "$MODEL_PATH" ]; then
    MODEL_SIZE=$(sudo -u opc du -h "$MODEL_PATH" | cut -f1)
    log "SUCCESS: Model file found at: $MODEL_PATH"
    log "Model size: $MODEL_SIZE"
else
    error_exit "Model file was NOT found at path: $MODEL_PATH"
fi

log "--- Phase 7: Starting LLM Server ---"
log "Creating systemd service for LLM server..."

# Create a systemd service file for better process management
cat > /etc/systemd/system/llm-server.service <<EOF
[Unit]
Description=LLM Server using llama-cpp-python
After=network.target

[Service]
Type=simple
User=opc
Group=opc
WorkingDirectory=/home/opc
Environment="PATH=$OPC_PATH_PREFIX:/usr/local/bin:/usr/bin:/bin"
ExecStart=/usr/bin/python3.11 -m llama_cpp.server --model $MODEL_PATH --host 0.0.0.0 --port 8000
Restart=always
RestartSec=10
StandardOutput=append:/var/log/llm_server.log
StandardError=append:/var/log/llm_server_error.log

[Install]
WantedBy=multi-user.target
EOF

log "Setting permissions on service file..."
chmod 644 /etc/systemd/system/llm-server.service

log "Reloading systemd daemon..."
systemctl daemon-reload || error_exit "Failed to reload systemd"

log "Starting LLM server service..."
systemctl start llm-server.service || error_exit "Failed to start LLM server service"

log "Enabling LLM server to start on boot..."
systemctl enable llm-server.service || log "WARNING: Failed to enable LLM server service"

log "--- Phase 8: Health Check ---"
log "Waiting for LLM server to become healthy..."
HEALTH_CHECK_MAX_ATTEMPTS=30  # 1 minute (30 * 2 seconds)
HEALTH_CHECK_ATTEMPT=0
SERVER_HEALTHY=false

while [ $HEALTH_CHECK_ATTEMPT -lt $HEALTH_CHECK_MAX_ATTEMPTS ]; do
  # Check the correct endpoint that llama-cpp-python server exposes
  if curl -s http://localhost:8000/v1/models 2>&1 | grep -q "object"; then
    log "SUCCESS: LLM server is responding to health checks"
    SERVER_HEALTHY=true
    break
  fi
  
  HEALTH_CHECK_ATTEMPT=$((HEALTH_CHECK_ATTEMPT + 1))
  log "Health check attempt $HEALTH_CHECK_ATTEMPT/$HEALTH_CHECK_MAX_ATTEMPTS..."
  sleep 2
done

if [ "$SERVER_HEALTHY" = false ]; then
    log "WARNING: Server did not respond to /v1/models endpoint within timeout period"
    log "Checking server status..."
    systemctl status llm-server.service --no-pager || true
    
    # Check if server is actually running even if health check failed
    if systemctl is-active --quiet llm-server.service; then
        log "Server process is running. Checking if it's listening on port 8000..."
        if ss -tulpn | grep -q ":8000"; then
            log "Server is listening on port 8000. Continuing..."
            log "Note: Server may still be initializing. It should be ready shortly."
            SERVER_HEALTHY=true
        fi
    fi
    
    if [ "$SERVER_HEALTHY" = false ]; then
        log "Last 50 lines of server log:"
        tail -n 50 /var/log/llm_server.log || true
        log "Last 50 lines of error log:"
        tail -n 50 /var/log/llm_server_error.log || true
        error_exit "LLM server failed to start properly"
    fi
fi

log "--- Phase 9: Final Verification ---"
log "Checking systemd service status..."
systemctl status llm-server.service --no-pager || true

log "Checking listening ports..."
ss -tulpn | grep :8000 || log "WARNING: Port 8000 not showing in netstat"

log "Checking firewall status..."
log "Firewalld status: $(systemctl is-active firewalld || echo 'inactive')"
log "Iptables rules for port 8000:"
iptables -L INPUT -n -v | grep 8000 || log "WARNING: Port 8000 not in iptables"

log "Disk usage after setup:"
df -h $MOUNT_POINT

log "=== STARTUP SCRIPT COMPLETED SUCCESSFULLY ==="
log "Server is ready to accept requests on port 8000"
log "View logs: journalctl -u llm-server.service -f"
log "Server stdout: tail -f /var/log/llm_server.log"
log "Server stderr: tail -f /var/log/llm_server_error.log"

# Create a status file to indicate successful completion
echo "$(date '+%Y-%m-%d %H:%M:%S') - Startup script completed successfully" > /var/log/startup-complete.flag

exit 0