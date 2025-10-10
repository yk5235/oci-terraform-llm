# This resource acts as a "blueprint" or template for the instances.
resource "oci_core_instance_configuration" "YKDemoInstanceConfig" {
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
        assign_public_ip = false # Instances are in a private subnet
      }

      source_details {
        source_type = "image"
        image_id    = data.oci_core_images.LatestImage.images[0].id
      }

      agent_config {
        is_management_disabled = false
        is_monitoring_disabled = false
        plugins_config {
          name          = "Bastion"
          desired_state = "ENABLED"
        }
      }

      # Using templatefile to render the startup script and securely inject variables.
      # DEFINITIVE FIX: The keys here now perfectly match the script template.
      metadata = {
        user_data = base64encode(templatefile("${path.module}/startup_script.sh.tpl", {
          hf_token = var.hf_token
          model_id = var.model_id
        }))
      }
    }
    # Attaches a new, dedicated block volume to each instance.
    block_volumes {
      create_details {
        availability_domain = data.oci_identity_availability_domains.ADs.availability_domains[0].name
        compartment_id      = var.compartment_ocid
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

# This resource creates a pool of instances from the blueprint.
resource "oci_core_instance_pool" "YKDemoInstancePool" {
  compartment_id            = oci_identity_compartment.YKDemoCompartment.id
  instance_configuration_id = oci_core_instance_configuration.YKDemoInstanceConfig.id
  size                      = var.instance_pool_size
  display_name              = "YKDemoInstancePool"

  placement_configurations {
    availability_domain = data.oci_identity_availability_domains.ADs.availability_domains[0].name
    primary_subnet_id   = oci_core_subnet.YKDemoPrivateSubnet.id
    fault_domains       = [data.oci_identity_fault_domains.FDs.fault_domains[0].name, data.oci_identity_fault_domains.FDs.fault_domains[1].name]
  }

  load_balancers {
    backend_set_name = oci_load_balancer_backend_set.YKDemoBackendSet.name
    load_balancer_id = oci_load_balancer_load_balancer.YKDemoLB.id
    port             = 8000
    vnic_selection   = "PrimaryVnic"
  }
}

