# tls.tf - NOT NEEDED, can be deleted or commented out
# This was originally intended for SSH access but is not used
# SSH keys are configured through OCI user profile instead

# resource "tls_private_key" "public_private_key_pair" {
#   algorithm = "RSA"
#   rsa_bits  = 2048
# }