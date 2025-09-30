# Creates the public load balancer
resource "oci_load_balancer_load_balancer" "YKDemoLB" {
  provider       = oci.homeregion
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  display_name   = "YKDemoLB"
  shape          = var.load_balancer_shape
  subnet_ids     = [oci_core_subnet.YKDemoPublicSubnet.id]

  shape_details {
    minimum_bandwidth_in_mbps = var.load_balancer_min_bandwidth
    maximum_bandwidth_in_mbps = var.load_balancer_max_bandwidth
  }
}

# Defines the backend set for the instance pool
resource "oci_load_balancer_backend_set" "YKDemoBackendSet" {
  provider         = oci.homeregion
  name             = "YKDemoBackendSet"
  load_balancer_id = oci_load_balancer_load_balancer.YKDemoLB.id
  policy           = "ROUND_ROBIN"

  health_checker {
    protocol         = "HTTP"
    port             = 8000
    url_path         = "/"
    retries          = 3
    timeout_in_millis = 3000
    # Corrected argument for the older provider version
    interval_ms      = 10000 
  }
}

# Creates a listener on the public IP for incoming traffic
resource "oci_load_balancer_listener" "YKDemoListener" {
  provider                  = oci.homeregion
  load_balancer_id          = oci_load_balancer_load_balancer.YKDemoLB.id
  name                      = "YKDemoListener"
  default_backend_set_name  = oci_load_balancer_backend_set.YKDemoBackendSet.name
  port                      = 80
  protocol                  = "HTTP"
}

