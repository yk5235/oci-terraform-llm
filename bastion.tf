# This file defines a small compute instance in the public subnet
# that acts as a secure "jump server" or bastion host.

resource "oci_core_instance" "bastion_host" {
  provider            = oci.homeregion
  compartment_id      = oci_identity_compartment.YKDemoCompartment.id
  display_name        = "YKDemo-BastionHost"
  shape               = "VM.Standard.E2.1.Micro" # Using an Always Free-eligible shape
  availability_domain = data.oci_identity_availability_domains.ADs.availability_domains[0].name

  # --- BACKWARD-COMPATIBLE SYNTAX ---
  # Using the deprecated 'image' argument to be compatible with the old
  # provider version that the environment is incorrectly loading.
  image = data.oci_core_images.LatestImage.images[0].id

  create_vnic_details {
    subnet_id        = oci_core_subnet.YKDemoPublicSubnet.id
    assign_public_ip = true
  }

  metadata = {
    ssh_authorized_keys = tls_private_key.public_private_key_pair.public_key_openssh
  }
}

