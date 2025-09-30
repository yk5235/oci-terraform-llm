output "compartment_id" {
  description = "The OCID of the YKDemoCompartment."
  value       = oci_identity_compartment.YKDemoCompartment.id
}

output "vcn_id" {
  description = "The OCID of the YKDemoVCN."
  value       = oci_core_virtual_network.YKDemoVCN.id
}

output "public_subnet_id" {
  description = "The OCID of the public subnet for the load balancer."
  value       = oci_core_subnet.YKDemoPublicSubnet.id
}

output "private_subnet_id" {
  description = "The OCID of the private subnet for the VLLM instances."
  value       = oci_core_subnet.YKDemoPrivateSubnet.id
}
