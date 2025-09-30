# This file defines the compute resources, including the instance configuration and instance pool.

# --- Instance Configuration (The Blueprint) ---
# This resource defines the template for each compute instance in the pool.
resource "oci_core_instance_configuration" "YKDemoInstanceConfig" {
  provider       = oci.homeregion
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  display_name   = "YKDemoInstanceConfig"

  instance_details {
    instance_type = "compute"

    launch_details {
      compartment_id = oci_identity_compartment.YKDemoCompartment.id
      shape          = var.shape

      shape_config {
        ocpus         = var.flex_shape_ocpus
        memory_in_gbs = var.flex_shape_memory
      }

      create_vnic_details {
        subnet_id        = oci_core_subnet.YKDemoPrivateSubnet.id
        # This line is the fix. It explicitly prevents a public IP on the instances.
        assign_public_ip = false
      }

      source_details {
        source_type = "image"
        image_id    = data.oci_core_images.LatestImage.images[0].id
      }

      metadata = {
        user_data = base64encode(file("${path.module}/setup_volume.sh"))
      }
    }

    /*
     Attach a new, dedicated block volume to each instance created from this blueprint.
    */
    block_volumes {
      create_details {
        availability_domain = data.oci_identity_availability_domains.ADs.availability_domains[0].name
        compartment_id      = oci_identity_compartment.YKDemoCompartment.id
        display_name        = "data-volume"
        size_in_gbs         = var.block_volume_size_in_gbs
      }

      attach_details {
        type         = "paravirtualized"
        display_name = "data-volume-attachment"
      }
    }
  }
}

# --- Instance Pool (The Factory) ---
# This resource takes the blueprint and creates a specified number of instances.
resource "oci_core_instance_pool" "YKDemoInstancePool" {
  provider                  = oci.homeregion
  compartment_id            = oci_identity_compartment.YKDemoCompartment.id
  instance_configuration_id = oci_core_instance_configuration.YKDemoInstanceConfig.id
  display_name              = "YKDemoInstancePool"
  size                      = var.instance_pool_size

  # This block tells the pool where to place the instances and is required.
  placement_configurations {
    availability_domain = data.oci_identity_availability_domains.ADs.availability_domains[0].name
    primary_subnet_id   = oci_core_subnet.YKDemoPrivateSubnet.id
    fault_domains       = [data.oci_identity_fault_domains.FDs.fault_domains[0].name, data.oci_identity_fault_domains.FDs.fault_domains[1].name]
  }

  load_balancers {
    load_balancer_id = oci_load_balancer_load_balancer.YKDemoLB.id
    backend_set_name = oci_load_balancer_backend_set.YKDemoBackendSet.name
    port             = 8000
    vnic_selection   = "PrimaryVnic"
  }
}

