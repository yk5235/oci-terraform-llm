# VCN
resource "oci_core_virtual_network" "YKDemoVCN" {
  cidr_block     = var.vcn_cidr
  dns_label      = "YKDemoVCN"
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  display_name   = "YKDemoVCN"
}

# Internet Gateway
resource "oci_core_internet_gateway" "YKDemoIGW" {
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  display_name   = "YKDemoIGW"
  vcn_id         = oci_core_virtual_network.YKDemoVCN.id
}

# Service Gateway
resource "oci_core_service_gateway" "YKDemoSGW" {
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  vcn_id         = oci_core_virtual_network.YKDemoVCN.id
  display_name   = "YKDemoSGW"
  services {
    service_id = data.oci_core_services.all_oci_services.services[0].id
  }
}

# NAT Gateway
resource "oci_core_nat_gateway" "YKDemoNAT" {
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  vcn_id         = oci_core_virtual_network.YKDemoVCN.id
  display_name   = "YKDemoNAT"
}

# Route Table for the Public Subnet
resource "oci_core_route_table" "YKDemoPublicRT" {
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  vcn_id         = oci_core_virtual_network.YKDemoVCN.id
  display_name   = "YKDemoPublicRT"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.YKDemoIGW.id
  }
}

# Route Table for the Private Subnet
resource "oci_core_route_table" "YKDemoPrivateRT" {
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  vcn_id         = oci_core_virtual_network.YKDemoVCN.id
  display_name   = "YKDemoPrivateRT"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.YKDemoNAT.id
  }
  route_rules {
    # CORRECTED: Dynamically look up the service CIDR name for the region
    destination       = data.oci_core_services.all_oci_services.services[0].cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.YKDemoSGW.id
  }
}

# Public Subnet Security List Rules (for the load balancer)
resource "oci_core_security_list" "YKDemoPublicSL" {
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  vcn_id         = oci_core_virtual_network.YKDemoVCN.id
  display_name   = "YKDemoPublicSL"

  # This new rule allows SSH access to the Bastion Host.
  ingress_security_rules {
    protocol    = "6" # TCP
    source      = "0.0.0.0/0" # WARNING: For production, this should be locked down to your specific IP.
    description = "Allow inbound SSH traffic to the Bastion Host."
    tcp_options {
      min = 22
      max = 22
    }
  }

  # Ingress rules
  ingress_security_rules {
    protocol    = "6" # TCP
    source      = "0.0.0.0/0"
    description = "Allow inbound traffic from the Internet to port 80 for the load balancer."
    tcp_options {
      min = 80
      max = 80
    }
  }

  ingress_security_rules {
    protocol    = "6" # TCP
    source      = "0.0.0.0/0"
    description = "Allow inbound traffic from the Internet to port 443 for the load balancer."
    tcp_options {
      min = 443
      max = 443
    }
  }

  # Egress rules
  egress_security_rules {
    protocol    = "6" # TCP
    destination = "10.0.2.0/24"
    description = "Allow outbound traffic to the private subnet for VLLM instances."
    tcp_options {
      min = 8000
      max = 8000
    }
  }

  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
    description = "Allow all outbound traffic to the Internet (e.g., for health checks)."
  }
}

# Private Subnet Security List Rules (for VLLM compute instances)
resource "oci_core_security_list" "YKDemoPrivateSL" {
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  vcn_id         = oci_core_virtual_network.YKDemoVCN.id
  display_name   = "YKDemoPrivateSL"

  # Ingress rules
  ingress_security_rules {
    protocol    = "6" # TCP
    source      = "10.0.1.0/24"
    description = "Allow inbound traffic from the public subnet (load balancer) on VLLM port 8000."
    tcp_options {
      min = 8000
      max = 8000
    }
  }

    # --- FIX ADDED HERE ---
  # Ingress from Bastion Host for SSH provisioning
  ingress_security_rules {
    protocol    = "6" # TCP
    source      = var.public_subnet_cidr
    description = "Allow SSH from Bastion/Public Subnet."
    tcp_options {
       min = 22
       max = 22
    }
  }

  # Egress rules
  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
    description = "Allow outbound traffic via the NAT gateway for updates or model pulls."
  }

  egress_security_rules {
    protocol    = "all"
    destination = "10.0.1.0/24"
    description = "Allow traffic to return to the public subnet for load balancer health checks."
  }
}

# Public Subnet (for the load balancer)
resource "oci_core_subnet" "YKDemoPublicSubnet" {
  compartment_id             = oci_identity_compartment.YKDemoCompartment.id
  vcn_id                     = oci_core_virtual_network.YKDemoVCN.id
  cidr_block                 = var.public_subnet_cidr
  display_name               = "YKDemoPublicSubnet"
  dns_label                  = "public"
  prohibit_public_ip_on_vnic = false
  route_table_id             = oci_core_route_table.YKDemoPublicRT.id
  security_list_ids          = [oci_core_security_list.YKDemoPublicSL.id]
}

# Private Subnet (for VLLM compute instances)
resource "oci_core_subnet" "YKDemoPrivateSubnet" {
  compartment_id             = oci_identity_compartment.YKDemoCompartment.id
  vcn_id                     = oci_core_virtual_network.YKDemoVCN.id
  cidr_block                 = var.private_subnet_cidr
  display_name               = "YKDemoPrivateSubnet"
  dns_label                  = "private"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.YKDemoPrivateRT.id
  security_list_ids          = [oci_core_security_list.YKDemoPrivateSL.id]
}

