# Compartment creation is skipped - using pre-created compartment
# Provide the compartment OCID in terraform.tfvars as compartment_ocid

# Original compartment creation code (commented out):
# resource "oci_identity_compartment" "DemoCompartment" {
#   provider       = oci.homeregion
#   name           = "DemoCompartment"
#   description    = "Demo Compartment Terraform"
#   compartment_id = var.compartment_ocid
#
#   provisioner "local-exec" {
#     command = "sleep 120"
#   }
# }