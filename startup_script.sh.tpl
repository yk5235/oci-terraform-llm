#!/bin/bash -ex
################################################################################
# OCI LLM Server Startup Script
# 
# Purpose: Automated deployment of llama-cpp-python server on Oracle Linux 8
# Model: Llama 3.2 3B Instruct (GGUF format)
# 
# This script:
#   1. Configures firewall (disables firewalld, uses iptables)
#   2. Mounts block storage volume
#   3. Installs system dependencies
#   4. Sets up Python environment and llama-cpp-python
#   5. Downloads LLM model from HuggingFace
#   6. Configures and starts systemd service
#   7. Performs health checks
#
# Variables injected by Terraform:
#   - ${hf_token}: HuggingFace API token
#   - ${model_id}: Model identifier (e.g., meta-llama/Llama-3.2-3B-Instruct)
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

# Log message with timestamp
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

# Log error and exit
error_exit() {
    log "ERROR: $1"
    exit 1
}

################################################################################
# CONFIGURATION VARIABLES
################################################################################

DEVICE="/dev/sdb"
MOUNT_POINT="/data"
MODEL_DIR="/data/model"
OPC_PATH_PREFIX="/home/opc/.local/bin"
CC_PATH="/opt/rh/gcc-toolset-12/root/usr/bin/gcc"
CXX_PATH="/opt/rh/gcc-toolset-12/root/usr/bin/g++"
CMAKE_ARGS="-DCMAKE_SHARED_LINKER_FLAGS=-lstdc++fs"

################################################################################
# STARTUP
################################################################################

log "=== LLM Server Deployment Started ==="
log "Hostname: $(hostname)"
log "OS Version: $(cat /etc/oracle-release)"
log "Date: $(date)"

################################################################################
# PHASE 1: FIREWALL CONFIGURATION
################################################################################
# Critical: Must disable firewalld first, as it overrides iptables rules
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
# Wait for block volume to attach, format, and mount
################################################################################

log "--- Phase 2: Block Volume Setup ---"

# Wait for block volume device (max 5 minutes)
MAX_WAIT=300
WAIT_COUNT=0
log "Waiting for block volume device: $DEVICE"

while [ ! -b "$DEVICE" ]; do
  if [ $WAIT_COUNT -ge $MAX_WAIT ]; then
    error_exit "Timeout: Device $DEVICE not found after $MAX_WAIT seconds"
  fi
  log "Waiting... ($WAIT_COUNT/$MAX_WAIT seconds)"
  sleep 5
  WAIT_COUNT=$((WAIT_COUNT + 5))
done

log "Device $DEVICE found. Creating XFS filesystem..."
mkfs.xfs -f $DEVICE || error_exit "Failed to create XFS filesystem"

log "Creating mount point: $MOUNT_POINT"
mkdir -p $MOUNT_POINT || error_exit "Failed to create mount point"

log "Mounting $DEVICE to $MOUNT_POINT"
mount $DEVICE $MOUNT_POINT || error_exit "Failed to mount device"

log "Adding to /etc/fstab for persistent mounting..."
echo "$DEVICE $MOUNT_POINT xfs defaults,nofail 0 2" >> /etc/fstab

log "Setting ownership to opc:opc..."
chown -R opc:opc $MOUNT_POINT || error_exit "Failed to set ownership"

log "Verifying mount..."
df -h $MOUNT_POINT || error_exit "Mount verification failed"

log "Block volume setup complete"

################################################################################
# PHASE 3: SYSTEM DEPENDENCIES
################################################################################
# Update system and install required packages
################################################################################

log "--- Phase 3: System Dependencies Installation ---"

log "Updating system packages (this may take several minutes)..."
yum update -y || log "WARNING: yum update completed with warnings"

log "Installing: python3.11, git, gcc-toolset-12, curl..."
yum install -y python3.11 python3.11-pip git gcc-toolset-12 curl || \
    error_exit "Failed to install system packages"

log "Verifying Python 3.11 installation..."
python3.11 --version || error_exit "Python 3.11 not found"

log "System dependencies installed successfully"

################################################################################
# PHASE 4: PYTHON ENVIRONMENT SETUP
################################################################################
# Install Python packages for the 'opc' user
################################################################################

log "--- Phase 4: Python Environment Setup ---"

log "Verifying GCC compiler..."
if [ ! -f "$CC_PATH" ]; then
    error_exit "GCC compiler not found at $CC_PATH"
fi

log "Upgrading pip for user 'opc'..."
sudo -u opc python3.11 -m pip install --upgrade pip --user || \
    error_exit "Failed to upgrade pip"

log "Installing huggingface-hub (includes CLI)..."
sudo -u opc python3.11 -m pip install --user huggingface-hub || \
    error_exit "Failed to install huggingface-hub"

log "Verifying huggingface-cli installation..."
if sudo -u opc bash -c "PATH=$OPC_PATH_PREFIX:\$PATH command -v huggingface-cli" > /dev/null 2>&1; then
    log "huggingface-cli found in PATH"
else
    error_exit "huggingface-cli not found after installation"
fi

log "Installing llama-cpp-python with server support..."
log "NOTE: This compilation takes 10-15 minutes"

sudo -u opc env \
    CC=$CC_PATH \
    CXX=$CXX_PATH \
    CMAKE_ARGS="$CMAKE_ARGS" \
    python3.11 -m pip install --user "llama-cpp-python[server]" || \
    error_exit "Failed to install llama-cpp-python"

log "Verifying llama-cpp-python installation..."
sudo -u opc python3.11 -c "import llama_cpp; print(f'Version: {llama_cpp.__version__}')" || \
    error_exit "llama-cpp-python verification failed"

log "Python environment setup complete"

################################################################################
# PHASE 5: HUGGING FACE AUTHENTICATION
################################################################################

log "--- Phase 5: HuggingFace Authentication ---"

log "Logging in to HuggingFace CLI..."
sudo -u opc bash -c "export PATH=$OPC_PATH_PREFIX:\$PATH && huggingface-cli login --token '${hf_token}'" || \
    error_exit "Failed to login to HuggingFace"

log "HuggingFace authentication successful"

################################################################################
# PHASE 6: MODEL DOWNLOAD
################################################################################
# Download the LLM model from HuggingFace
################################################################################

log "--- Phase 6: Model Download ---"

log "Creating model directory: $MODEL_DIR"
sudo -u opc mkdir -p "$MODEL_DIR" || error_exit "Failed to create model directory"

log "Model ID: ${model_id}"
MODEL_BASENAME=$(basename "${model_id}")
log "Model basename: $MODEL_BASENAME"

# Determine repository based on model type
if [[ "${model_id}" == *"Llama-3.2"* ]] || [[ "${model_id}" == *"llama-3.2"* ]]; then
    log "Detected Llama 3.2 - using bartowski's GGUF repository"
    REPO_ID="bartowski/$MODEL_BASENAME-GGUF"
    FILENAME="$MODEL_BASENAME-Q4_K_M.gguf"
else
    log "Using TheBloke's GGUF repository"
    REPO_ID="TheBloke/$MODEL_BASENAME-GGUF"
    FILENAME="$MODEL_BASENAME.Q4_K_M.gguf"
fi

MODEL_PATH="$MODEL_DIR/$FILENAME"

log "Repository: $REPO_ID"
log "Filename: $FILENAME"
log "Target path: $MODEL_PATH"

log "Starting model download (may take 15-30 minutes)..."
DOWNLOAD_START=$(date +%s)

# Attempt download with 2-hour timeout
if ! timeout 7200 sudo -u opc bash -c "export PATH=$OPC_PATH_PREFIX:\$PATH && \
    huggingface-cli download '$REPO_ID' '$FILENAME' \
    --local-dir '$MODEL_DIR' \
    --local-dir-use-symlinks False" 2>&1 | tee /var/log/model_download.log; then
    
    log "Primary download failed. Attempting alternatives..."
    
    # Check if it was a 404 error
    if grep -q "404\|Repository Not Found" /var/log/model_download.log; then
        log "Repository not found. Trying bartowski as fallback..."
        
        if [[ "$REPO_ID" != bartowski/* ]]; then
            REPO_ID="bartowski/$MODEL_BASENAME-GGUF"
            log "Trying: $REPO_ID"
            
            timeout 7200 sudo -u opc bash -c "export PATH=$OPC_PATH_PREFIX:\$PATH && \
                huggingface-cli download '$REPO_ID' '$FILENAME' \
                --local-dir '$MODEL_DIR' \
                --local-dir-use-symlinks False" || \
                error_exit "All download attempts failed"
        else
            # Try different quantization levels
            log "Trying alternative quantization levels..."
            for QUANT in "Q5_K_M" "Q4_0" "Q8_0"; do
                log "Attempting: $QUANT"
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
            
            [ -f "$MODEL_PATH" ] || error_exit "Could not find compatible GGUF model"
        fi
    else
        error_exit "Model download failed. Check /var/log/model_download.log"
    fi
fi

DOWNLOAD_END=$(date +%s)
DOWNLOAD_TIME=$((DOWNLOAD_END - DOWNLOAD_START))
log "Model download completed in $DOWNLOAD_TIME seconds"

# Verify download
if sudo -u opc [ -f "$MODEL_PATH" ]; then
    MODEL_SIZE=$(sudo -u opc du -h "$MODEL_PATH" | cut -f1)
    log "SUCCESS: Model verified at $MODEL_PATH (Size: $MODEL_SIZE)"
else
    error_exit "Model file not found at $MODEL_PATH"
fi

################################################################################
# PHASE 7: SYSTEMD SERVICE SETUP
################################################################################
# Configure LLM server as a systemd service for automatic management
################################################################################

log "--- Phase 7: Systemd Service Configuration ---"

log "Creating systemd service file..."
cat > /etc/systemd/system/llm-server.service << SERVICEEOF
[Unit]
Description=LLM Server using llama-cpp-python
After=network.target
Documentation=https://github.com/abetlen/llama-cpp-python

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
# PHASE 8: HEALTH CHECK
################################################################################
# Verify the server is responding correctly
################################################################################

log "--- Phase 8: Health Check ---"

HEALTH_CHECK_MAX_ATTEMPTS=30
HEALTH_CHECK_ATTEMPT=0
SERVER_HEALTHY=false

log "Waiting for server to respond (max 60 seconds)..."

while [ $HEALTH_CHECK_ATTEMPT -lt $HEALTH_CHECK_MAX_ATTEMPTS ]; do
    if curl -s http://localhost:8000/v1/models 2>&1 | grep -q "object"; then
        log "SUCCESS: Server is responding correctly"
        SERVER_HEALTHY=true
        break
    fi
    
    HEALTH_CHECK_ATTEMPT=$((HEALTH_CHECK_ATTEMPT + 1))
    log "Health check attempt $HEALTH_CHECK_ATTEMPT/$HEALTH_CHECK_MAX_ATTEMPTS..."
    sleep 2
done

# If health check failed, provide diagnostic information
if [ "$SERVER_HEALTHY" = false ]; then
    log "WARNING: Server did not respond to health checks"
    log "Checking server status..."
    systemctl status llm-server.service --no-pager || true
    
    # Check if server is at least running
    if systemctl is-active --quiet llm-server.service; then
        log "Server process is running..."
        if ss -tulpn | grep -q ":8000"; then
            log "Server is listening on port 8000"
            log "Server may still be initializing. Continuing anyway..."
            SERVER_HEALTHY=true
        fi
    fi
    
    # If still not healthy, show logs and exit
    if [ "$SERVER_HEALTHY" = false ]; then
        log "Last 50 lines of server log:"
        tail -n 50 /var/log/llm_server.log || true
        log "Last 50 lines of error log:"
        tail -n 50 /var/log/llm_server_error.log || true
        error_exit "LLM server failed to start properly"
    fi
fi

################################################################################
# PHASE 9: FINAL VERIFICATION
################################################################################

log "--- Phase 9: Final Verification ---"

log "Service status:"
systemctl status llm-server.service --no-pager || true

log "Listening ports:"
ss -tulpn | grep :8000 || log "WARNING: Port 8000 not visible"

log "Firewall status:"
log "  - firewalld: $(systemctl is-active firewalld || echo 'inactive')"
log "  - iptables port 8000: $(iptables -L INPUT -n -v | grep -c 8000 || echo '0') rule(s)"

log "Disk usage:"
df -h $MOUNT_POINT

log "Model information:"
log "  - Path: $MODEL_PATH"
log "  - Size: $MODEL_SIZE"

################################################################################
# COMPLETION
################################################################################

log "=== LLM Server Deployment Complete ==="
log "Server is ready at: http://$(hostname -I | awk '{print $1}'):8000"
log ""
log "Useful commands:"
log "  - View logs: journalctl -u llm-server.service -f"
log "  - Service status: systemctl status llm-server.service"
log "  - Server logs: tail -f /var/log/llm_server.log"
log "  - Test API: curl http://localhost:8000/v1/models"

# Create completion flag
echo "$(date '+%Y-%m-%d %H:%M:%S') - Deployment completed successfully" > /var/log/startup-complete.flag

exit 0