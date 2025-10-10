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
    destination       = data.oci_core_services.all_oci_services.services[0].cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.YKDemoSGW.id
  }
}

# Public Subnet Security List
resource "oci_core_security_list" "YKDemoPublicSL" {
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  vcn_id         = oci_core_virtual_network.YKDemoVCN.id
  display_name   = "YKDemoPublicSL"
  ingress_security_rules {
    protocol    = "6" # TCP
    source      = "0.0.0.0/0"
    description = "Allow inbound web traffic."
    tcp_options {
      min = 80
      max = 80
    }
  }
  ingress_security_rules {
    protocol    = "6" # TCP
    source      = "0.0.0.0/0"
    tcp_options {
      min = 443
      max = 443
    }
  }
  ingress_security_rules {
    protocol    = "6" # TCP
    source      = "0.0.0.0/0"
    description = "Allow SSH to Bastion."
    tcp_options {
      min = 22
      max = 22
    }
  }
  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }
}

# Private Subnet Security List
resource "oci_core_security_list" "YKDemoPrivateSL" {
  compartment_id = oci_identity_compartment.YKDemoCompartment.id
  vcn_id         = oci_core_virtual_network.YKDemoVCN.id
  display_name   = "YKDemoPrivateSL"
  ingress_security_rules {
    protocol    = "6" # TCP
    source      = var.public_subnet_cidr
    description = "Allow traffic from LB on port 8000."
    tcp_options {
      min = 8000
      max = 8000
    }
  }
  ingress_security_rules {
    protocol    = "6" # TCP
    source      = var.public_subnet_cidr
    description = "Allow SSH from Bastion/Public Subnet."
    tcp_options {
      min = 22
      max = 22
    }
  }
  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }
}

# Public Subnet
resource "oci_core_subnet" "YKDemoPublicSubnet" {
  cidr_block                 = var.public_subnet_cidr
  display_name               = "YKDemoPublicSubnet"
  dns_label                  = "public"
  compartment_id             = oci_identity_compartment.YKDemoCompartment.id
  vcn_id                     = oci_core_virtual_network.YKDemoVCN.id
  route_table_id             = oci_core_route_table.YKDemoPublicRT.id
  security_list_ids          = [oci_core_security_list.YKDemoPublicSL.id]
  prohibit_public_ip_on_vnic = false
}

# Private Subnet
resource "oci_core_subnet" "YKDemoPrivateSubnet" {
  cidr_block                 = var.private_subnet_cidr
  display_name               = "YKDemoPrivateSubnet"
  dns_label                  = "private"
  compartment_id             = oci_identity_compartment.YKDemoCompartment.id
  vcn_id                     = oci_core_virtual_network.YKDemoVCN.id
  route_table_id             = oci_core_route_table.YKDemoPrivateRT.id
  security_list_ids          = [oci_core_security_list.YKDemoPrivateSL.id]
  prohibit_public_ip_on_vnic = true
}

