#!/bin/bash
# This script is executed remotely by Terraform after the instance is created.
# It prepares the block volume and then installs and runs the LLM server.

# Assign the command-line arguments to variables for clarity.
# These will be passed by the remote-exec provisioner.
HF_TOKEN="${1}"
MODEL_ID="${2}"

# --- Phase 1: Prepare and Mount the Block Volume ---
DEVICE="/dev/sdb"
MOUNT_POINT="/data"

echo "Starting block volume setup..."

# Wait for the block volume device to be available after attachment.
while [ ! -b "$DEVICE" ]; do
  echo "Waiting for device $DEVICE to become available..."
  sleep 5
done
echo "Device $DEVICE found."

# Format the block volume with an XFS file system.
echo "Formatting $DEVICE with xfs..."
sudo mkfs.xfs -f $DEVICE

# Create the mount point directory.
echo "Creating mount point $MOUNT_POINT..."
sudo mkdir -p $MOUNT_POINT

# Mount the block volume.
echo "Mounting $DEVICE to $MOUNT_POINT..."
sudo mount $DEVICE $MOUNT_POINT

# Add the mount to /etc/fstab to make it persistent across reboots.
echo "Adding mount to /etc/fstab for persistence..."
echo "$DEVICE $MOUNT_POINT xfs defaults,nofail 0 2" | sudo tee -a /etc/fstab

echo "Block volume setup complete. Volume is mounted at $MOUNT_POINT."

# --- Phase 2: Install LLM System Dependencies ---
echo "Updating system and installing LLM dependencies..."
sudo yum update -y
sudo yum install -y git wget make gcc gcc-c++

# --- Phase 3: Download and Compile the Inference Server (llama.cpp) ---
echo "Downloading and compiling llama.cpp..."
cd /home/opc
git clone https://github.com/ggerganov/llama.cpp.git
cd llama.cpp
make

# --- Phase 4: Download the LLM Model ---
echo "Creating model directory at $MOUNT_POINT/model..."
mkdir -p "$MOUNT_POINT/model"

echo "Downloading model: $MODEL_ID..."
# Construct the download URL for a GGUF version of the model.
# This assumes a quantized model is available from 'TheBloke' repository, a common practice.
# Note: The exact URL might need to be adjusted based on the specific model.
MODEL_FILENAME=$(echo "$MODEL_ID" | cut -d'/' -f2).Q4_K_M.gguf
MODEL_URL="https://huggingface.co/TheBloke/${MODEL_ID}-GGUF/resolve/main/${MODEL_FILENAME}"

wget --header="Authorization: Bearer ${HF_TOKEN}" -O "$MOUNT_POINT/model/${MODEL_FILENAME}" "$MODEL_URL"

echo "Model download complete."

# --- Phase 5: Set Ownership ---
echo "Setting final file ownership..."
sudo chown -R opc:opc "$MOUNT_POINT"
sudo chown -R opc:opc /home/opc/llama.cpp

# --- Phase 6: Start the Server ---
# This command starts the inference server as the 'opc' user.
# It listens on all network interfaces (0.0.0.0) on port 8000.
# The '&' runs the process in the background.
echo "Starting the LLM inference server..."
sudo -u opc /home/opc/llama.cpp/server -m "$MOUNT_POINT/model/${MODEL_FILENAME}" --host 0.0.0.0 --port 8000 &

echo "Startup script finished successfully."

