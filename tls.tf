# This resource generates a new 2048-bit RSA key pair on each run.
# This key is used for both the bastion host and the instance pool.
resource "tls_private_key" "public_private_key_pair" {
  algorithm = "RSA"
  rsa_bits  = 2048
}