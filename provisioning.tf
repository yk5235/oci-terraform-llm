# This file contains the logic to connect to each private instance
# through the bastion host and run the startup script.

# Introduce a delay after the instance pool is created to allow instances to be fully provisioned.
resource "time_sleep" "wait_for_instances" {
  create_duration = "2m" # Wait for 2 minutes

  # This ensures the sleep only happens after the pool resource is "stable".
  depends_on = [oci_core_instance_pool.YKDemoInstancePool]
}

# Step 1: Get the list of instance OCIDs from the pool.
# This data source will only run AFTER the time_sleep is complete.
data "oci_core_instance_pool_instances" "pool_instances" {
  provider         = oci.homeregion
  compartment_id   = var.compartment_ocid
  instance_pool_id = oci_core_instance_pool.YKDemoInstancePool.id

  # This explicit dependency is key to solving the for_each error.
  depends_on = [time_sleep.wait_for_instances]
}

# Step 2: Look up the full details for each instance using its OCID.
# The for_each creates a map of instances, keyed by their OCID.
data "oci_core_instance" "pool_instance_details" {
  for_each = toset(data.oci_core_instance_pool_instances.pool_instances.instances.*.id)

  instance_id = each.key
}

# This resource uses a for_each loop to run a provisioner on each instance in the pool.
resource "null_resource" "instance_provisioner" {
  # This for_each now iterates over the map of detailed instance data we just created.
  for_each = data.oci_core_instance.pool_instance_details

  # This trigger block ensures that if the private key or bastion IP changes, the provisioner re-runs.
  triggers = {
    private_key_pem = tls_private_key.public_private_key_pair.private_key_pem
    bastion_ip      = oci_core_instance.bastion_host.public_ip
    instance_id     = each.key # Trigger if the instance ID changes
  }

  # The connection block tells Terraform how to SSH into the instance.
  # It tunnels through the bastion host.
  connection {
    type        = "ssh"
    user        = "opc"
    private_key = tls_private_key.public_private_key_pair.private_key_pem
    # This now correctly references the private_ip from the detailed instance data.
    host = each.value.private_ip

    bastion_host        = oci_core_instance.bastion_host.public_ip
    bastion_user        = "opc"
    bastion_private_key = tls_private_key.public_private_key_pair.private_key_pem
  }

  # First, copy the startup script to the remote instance.
  provisioner "file" {
    source      = "${path.module}/startup_script.sh"
    destination = "/tmp/startup_script.sh"
  }

  # Then, make the script executable and run it, passing in the required variables.
  provisioner "remote-exec" {
    inline = [
      "chmod +x /tmp/startup_script.sh",
      "sudo /tmp/startup_script.sh '${var.hf_token}' '${var.model_id}'"
    ]
  }
}

