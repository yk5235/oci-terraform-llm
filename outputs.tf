
# Output for the Load Balancer Public IP
output "load_balancer_public_ip" {
  description = "The public IP address of the load balancer."
  value       = oci_load_balancer_load_balancer.LLMDemoLB.ip_address_details[0].ip_address
}