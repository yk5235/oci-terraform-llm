# This file contains the logic to connect to the instances in the pool
# after they are created and run the setup script on them.

# First, we need to get the details of the instances that were created by the pool.
# The data source queries OCI for all instances that are part of our instance pool.
data "oci_core_instance_pool_instances" "pool_instances" {
  provider         = oci.homeregion
  compartment_id   = oci_identity_compartment.YKDemoCompartment.id
  instance_pool_id = oci_core_instance_pool.YKDemoInstancePool.id

  # This explicit dependency ensures that this data source only runs *after*
  # the instance pool has finished creating all its instances.
  depends_on = [oci_core_instance_pool.YKDemoInstancePool]
}

# The null_resource is a powerful tool for running provisioners.
# We use a `for_each` loop to create one of these resources for each instance
# found by the data source, allowing us to provision them in parallel.
resource "null_resource" "instance_provisioner" {
  # Create one provisioner resource for each instance in the pool.
  for_each = { for inst in data.oci_core_instance_pool_instances.pool_instances.instances : inst.id => inst }

  # The connection block tells Terraform how to SSH into the instance.
  # It connects to the instance's private IP by tunneling through the bastion host.
  connection {
    type        = "ssh"
    user        = "opc"
    private_key = tls_private_key.public_private_key_pair.private_key_pem
    host        = each.value.private_ip # The private IP of the specific instance in the loop

    # Bastion host configuration to securely access the private instance
    bastion_host        = oci_core_instance.bastion_host.public_ip
    bastion_user        = "opc"
    bastion_private_key = tls_private_key.public_private_key_pair.private_key_pem
  }

  # The file provisioner copies the startup script to the remote instance.
  provisioner "file" {
    source      = "${path.module}/startup_script.sh"
    destination = "/tmp/startup_script.sh"
  }

  # The remote-exec provisioner runs commands on the remote instance.
  provisioner "remote-exec" {
    inline = [
      "chmod +x /tmp/startup_script.sh",
      # Execute the script, passing the Hugging Face token and model ID as arguments.
      "sudo /tmp/startup_script.sh '${var.hf_token}' '${var.model_id}'"
    ]
  }

  # This trigger ensures the provisioner re-runs if the script content changes.
  triggers = {
    script_hash = filemd5("${path.module}/startup_script.sh")
  }
}

