# This resource creates the public-facing Load Balancer.
resource "oci_load_balancer_load_balancer" "LLMDemoLB" {
  compartment_id = var.compartment_ocid
  display_name   = "LLMDemoLB"
  shape          = var.load_balancer_shape
  subnet_ids     = [oci_core_subnet.LLMDemoPublicSubnet.id]

  shape_details {
    minimum_bandwidth_in_mbps = var.load_balancer_min_bandwidth
    maximum_bandwidth_in_mbps = var.load_balancer_max_bandwidth
  }
}

# This resource defines the backend set, which is a logical grouping of the
# instances in the pool that will receive traffic.
resource "oci_load_balancer_backend_set" "LLMDemoBackendSet" {
  name             = "LLMDemoBackendSet"
  load_balancer_id = oci_load_balancer_load_balancer.LLMDemoLB.id
  policy           = "ROUND_ROBIN"

  # Health check configured for llama-cpp-python server
  health_checker {
    protocol          = "HTTP"
    port              = 8000
    url_path          = "/v1/models"
    interval_ms       = 10000
    timeout_in_millis = 3000
    retries           = 3
    return_code       = 200
  }
}

# This resource creates the listener, which opens a public port on the
# load balancer and forwards traffic to the backend set.
resource "oci_load_balancer_listener" "LLMDemoListener" {
  load_balancer_id         = oci_load_balancer_load_balancer.LLMDemoLB.id
  name                     = "LLMDemoListener"
  default_backend_set_name = oci_load_balancer_backend_set.LLMDemoBackendSet.name
  port                     = 80
  protocol                 = "HTTP"
}