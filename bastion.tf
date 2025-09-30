# This file defines the Bastion Host (Jump Server) used for secure access to private instances.

resource "oci_core_instance" "YKDemoBastion" {
  provider            = oci.homeregion
  compartment_id      = oci_identity_compartment.YKDemoCompartment.id
  display_name        = "YKDemo-BastionHost"
  shape               = "VM.Standard.E2.1.Micro" # Using an OCI Always Free shape to minimize cost
  availability_domain = data.oci_identity_availability_domains.ADs.availability_domains[0].name

  create_vnic_details {
    subnet_id        = oci_core_subnet.YKDemoPublicSubnet.id
    assign_public_ip = true # This instance needs a public IP to be accessible
  }

  source_details {
    source_type = "image"
    image_id    = data.oci_core_images.LatestImage.images[0].id
  }

  # Use the same SSH key generated in tls.tf for secure access
  metadata = {
    ssh_authorized_keys = tls_private_key.public_private_key_pair.public_key_openssh
  }

  # This provisioner adds a short delay to ensure the bastion is fully booted
  # and the network is ready before other resources try to connect through it.
  provisioner "local-exec" {
    command = "sleep 90"
  }
}

# Add an output to easily find the bastion's public IP after it's created.
output "bastion_public_ip" {
  description = "The public IP address of the Bastion Host."
  value       = oci_core_instance.YKDemoBastion.public_ip
}

