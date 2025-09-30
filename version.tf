terraform {
  required_providers {
    # For the OCI provider, we remove the version constraint to allow
    # Terraform to download the latest version.
    oci = {
      source = "hashicorp/oci"
    }

    # The TLS provider is still needed for SSH key generation.
    tls = {
      source  = "hashicorp/tls"
      version = ">= 4.0.0"
    }

    # The Time provider is needed for the time_sleep resource.
    time = {
      source  = "hashicorp/time"
      version = ">= 0.9.1"
    }
  }
}