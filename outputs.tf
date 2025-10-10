# Output for the Compartment OCID
output "compartment_ocid" {
  description = "The OCID of the newly created compartment."
  value       = oci_identity_compartment.YKDemoCompartment.id
}

# Output for the Load Balancer Public IP
output "load_balancer_public_ip" {
  description = "The public IP address of the load balancer."
  # Using the backward-compatible syntax for older OCI providers where
  # ip_addresses is a simple list of strings, not a list of objects.
  value       = oci_load_balancer_load_balancer.YKDemoLB.ip_addresses[0]
}

# Output for the SSH Private Key for manual debugging if needed.
# This key is not used by the user_data script.
output "ssh_private_key_pem" {
  description = "The private SSH key (for manual debugging via a bastion if one were created)."
  value       = tls_private_key.public_private_key_pair.private_key_pem
  sensitive   = true
}

output "ssh_public_key_openssh" {
  description = "The public SSH key in OpenSSH format."
  value       = tls_private_key.public_private_key_pair.public_key_openssh
}

