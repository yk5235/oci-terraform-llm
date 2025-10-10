#!/bin/bash
# This script is run by cloud-init on the first boot of the instance.
# It prepares and mounts the secondary block volume for use.

# Define the device name for the second block volume and the mount point.
# For paravirtualized attachments on Oracle Linux, the first attached volume is typically /dev/sdb.
DEVICE="/dev/sdb"
MOUNT_POINT="/data"

echo "Starting block volume setup script..."

# Wait for the device to be available.
while [ ! -b "$DEVICE" ]; do
  echo "Waiting for device $DEVICE to be available..."
  sleep 5
done
echo "Device $DEVICE is available."

# Format the block volume with an XFS file system.
# The -f flag forces formatting without interactive confirmation.
echo "Formatting $DEVICE with xfs..."
sudo mkfs.xfs -f $DEVICE

# Create the mount point directory.
echo "Creating mount point $MOUNT_POINT..."
sudo mkdir -p $MOUNT_POINT

# Mount the block volume.
echo "Mounting $DEVICE to $MOUNT_POINT..."
sudo mount $DEVICE $MOUNT_POINT

# Add the mount to /etc/fstab to make it persistent across reboots.
# The 'nofail' option prevents the system from failing to boot if the volume is not available.
echo "Adding mount to /etc/fstab for persistence..."
echo "$DEVICE $MOUNT_POINT xfs defaults,nofail 0 2" | sudo tee -a /etc/fstab

# Change the ownership of the mount point to the 'opc' user.
echo "Changing ownership of $MOUNT_POINT to opc user..."
sudo chown -R opc:opc $MOUNT_POINT

echo "Block volume setup complete. Volume is mounted at $MOUNT_POINT."

