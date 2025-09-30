# Generates a new RSA 4096-bit private key for SSH access
resource "tls_private_key" "instance_ssh_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}
