resource "oci_identity_compartment" "YKDemoCompartment" {
  provider       = oci.homeregion
  name           = "YKDemoCompartment"
  description    = "YK Demo Compartment Terraform"
  compartment_id = var.compartment_ocid

  provisioner "local-exec" {
    # Changed from the Windows 'powershell' command to the Linux 'sleep' command.
    command = "sleep 120"
  }
}

