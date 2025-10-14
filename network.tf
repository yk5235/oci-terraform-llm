# VCN
resource "oci_core_virtual_network" "LLMDemoVCN" {
  cidr_block     = var.vcn_cidr
  dns_label      = "llmdemovcn"
  compartment_id = var.compartment_ocid
  display_name   = "LLMDemoVCN"
}

# Internet Gateway
resource "oci_core_internet_gateway" "LLMDemoIGW" {
  compartment_id = var.compartment_ocid
  display_name   = "LLMDemoIGW"
  vcn_id         = oci_core_virtual_network.LLMDemoVCN.id
}

# Service Gateway
resource "oci_core_service_gateway" "LLMDemoSGW" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_virtual_network.LLMDemoVCN.id
  display_name   = "LLMDemoSGW"
  services {
    service_id = data.oci_core_services.all_oci_services.services[0].id
  }
}

# NAT Gateway
resource "oci_core_nat_gateway" "LLMDemoNAT" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_virtual_network.LLMDemoVCN.id
  display_name   = "LLMDemoNAT"
}

# Route Table for the Public Subnet
resource "oci_core_route_table" "LLMDemoPublicRT" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_virtual_network.LLMDemoVCN.id
  display_name   = "LLMDemoPublicRT"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.LLMDemoIGW.id
  }
}

# Route Table for the Private Subnet
resource "oci_core_route_table" "LLMDemoPrivateRT" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_virtual_network.LLMDemoVCN.id
  display_name   = "LLMDemoPrivateRT"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.LLMDemoNAT.id
  }
  route_rules {
    destination       = data.oci_core_services.all_oci_services.services[0].cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.LLMDemoSGW.id
  }
}

# Public Subnet Security List
resource "oci_core_security_list" "LLMDemoPublicSL" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_virtual_network.LLMDemoVCN.id
  display_name   = "LLMDemoPublicSL"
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
resource "oci_core_security_list" "LLMDemoPrivateSL" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_virtual_network.LLMDemoVCN.id
  display_name   = "LLMDemoPrivateSL"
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
resource "oci_core_subnet" "LLMDemoPublicSubnet" {
  cidr_block                 = var.public_subnet_cidr
  display_name               = "LLMDemoPublicSubnet"
  dns_label                  = "public"
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_virtual_network.LLMDemoVCN.id
  route_table_id             = oci_core_route_table.LLMDemoPublicRT.id
  security_list_ids          = [oci_core_security_list.LLMDemoPublicSL.id]
  prohibit_public_ip_on_vnic = false
}

# Private Subnet
resource "oci_core_subnet" "LLMDemoPrivateSubnet" {
  cidr_block                 = var.private_subnet_cidr
  display_name               = "LLMDemoPrivateSubnet"
  dns_label                  = "private"
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_virtual_network.LLMDemoVCN.id
  route_table_id             = oci_core_route_table.LLMDemoPrivateRT.id
  security_list_ids          = [oci_core_security_list.LLMDemoPrivateSL.id]
  prohibit_public_ip_on_vnic = true
}