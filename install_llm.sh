#!/bin/bash
# This script is run by the remote-exec provisioner.
# It installs the LLM server and downloads the model onto the prepared block volume.

# Arguments passed from the Terraform provisioner
HF_TOKEN="$1"
MODEL_ID="$2"
MOUNT_POINT="/data"

echo "Starting LLM installation script..."

# --- Phase 1: Install System Dependencies ---
echo "Updating system and installing dependencies..."
sudo yum update -y
sudo yum install -y git wget make gcc gcc-c++

# --- Phase 2: Download and Compile the Inference Server (llama.cpp) ---
echo "Downloading and compiling llama.cpp server..."
cd /home/opc
git clone https://github.com/ggerganov/llama.cpp.git
cd llama.cpp
make

echo "llama.cpp compilation complete."

# --- Phase 3: Download the LLM Model ---
echo "Downloading LLM model to the block volume at $MOUNT_POINT..."

# Create a directory for the model on the mounted volume
sudo mkdir -p "$MOUNT_POINT/model"

# Construct the model filename and download URL
# This assumes a GGUF format from a repository by "TheBloke", which is a common source.
MODEL_FILENAME=$(basename "$MODEL_ID").Q4_K_M.gguf
MODEL_URL="https://huggingface.co/TheBloke/${MODEL_ID}-GGUF/resolve/main/${MODEL_FILENAME}"

# Use wget with the Hugging Face token to download the model
wget --header="Authorization: Bearer ${HF_TOKEN}" -O "$MOUNT_POINT/model/${MODEL_FILENAME}" "$MODEL_URL"

echo "Model download complete."

# --- Phase 4: Start the Server ---
echo "Starting the LLM inference server..."

# This command starts the server as the 'opc' user, pointing to the model on the block volume.
# It listens on all network interfaces (0.0.0.0) on port 8000.
# The '&' runs the process in the background.
sudo -u opc /home/opc/llama.cpp/server -m "$MOUNT_POINT/model/${MODEL_FILENAME}" --host 0.0.0.0 --port 8000 &

# --- Phase 5: Set Ownership ---
# Ensures the 'opc' user has full access to all files.
sudo chown -R opc:opc /home/opc/llama.cpp
sudo chown -R opc:opc "$MOUNT_POINT/model"

echo "LLM installation script finished successfully."

