# Gets a list of Availability Domains in the current region
data "oci_identity_availability_domains" "ADs" {
  compartment_id = var.tenancy_ocid
}

# Gets the service details for the "All Services in Oracle Services Network"
data "oci_core_services" "all_oci_services" {
  filter {
    name   = "name"
    values = ["All .* Services In Oracle Services Network"]
    regex  = true
  }
}

# Gets a list of Fault Domains in the primary Availability Domain
data "oci_identity_fault_domains" "FDs" {
  availability_domain = local.default_availability_domain
  compartment_id      = var.tenancy_ocid
}

# Gets the latest image based on the selected OS and version
data "oci_core_images" "LatestImage" {
  compartment_id           = var.tenancy_ocid
  operating_system         = var.instance_os
  operating_system_version = var.linux_os_version
  shape                    = var.shape
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

# Gets the home region for the tenancy
data "oci_identity_region_subscriptions" "home_region_subscriptions" {
  tenancy_id = var.tenancy_ocid

  filter {
    name   = "is_home_region"
    values = [true]
  }
}

