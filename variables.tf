# Provider Variables
variable "tenancy_ocid" {
  type        = string
  description = "The OCID of the tenancy."
}

variable "user_ocid" {
  type        = string
  description = "The OCID of the user."
}

variable "fingerprint" {
  type        = string
  description = "The fingerprint for the API key."
}

variable "private_key_path" {
  type        = string
  description = "The path to the private key file."
}

variable "region" {
  type        = string
  description = "The OCI region to create resources in."
}

# Compartment Variables
variable "compartment_ocid" {
  type        = string
  description = "The OCID of the compartment to create the new compartment within."
}

# Networking Variables
variable "vcn_cidr" {
  type        = string
  description = "The CIDR block for the VCN."
  default     = "10.0.0.0/16"
  validation {
    condition     = can(cidrnetmask(var.vcn_cidr))
    error_message = "The vcn_cidr value must be a valid CIDR block."
  }
}

variable "public_subnet_cidr" {
  type        = string
  description = "The CIDR block for the public subnet."
  default     = "10.0.1.0/24"
  validation {
    condition     = can(cidrnetmask(var.public_subnet_cidr))
    error_message = "The public_subnet_cidr value must be a valid CIDR block."
  }
}

variable "private_subnet_cidr" {
  type        = string
  description = "The CIDR block for the private subnet."
  default     = "10.0.2.0/24"
  validation {
    condition     = can(cidrnetmask(var.private_subnet_cidr))
    error_message = "The private_subnet_cidr value must be a valid CIDR block."
  }
}

# Compute Variables
variable "shape" {
  default     = "VM.Standard.E4.Flex"
  description = "Shape for the compute instance."
  validation {
    condition     = contains(["VM.Standard.E3.Flex", "VM.Standard.E4.Flex", "VM.Standard.A1.Flex", "VM.Optimized3.Flex"], var.shape)
    error_message = "Shape must be one of the supported shapes: VM.Standard.E3.Flex, VM.Standard.E4.Flex, VM.Standard.A1.Flex, or VM.Optimized3.Flex."
  }
}

variable "flex_shape_ocpus" {
  description = "The number of OCPUs for flexible compute shapes."
  default     = 1
}

variable "flex_shape_memory" {
  description = "The amount of memory (in GB) for flexible compute shapes."
  default     = 16
}

variable "instance_pool_size" {
  type        = number
  description = "The number of instances to create in the instance pool."
  default     = 2
}

# Operating System Variables
variable "instance_os" {
  description = "The operating system for the compute instance."
  default     = "Oracle Linux"
}

variable "linux_os_version" {
  description = "The version of the operating system for the compute instance."
  default     = "8"
}

# Load Balancer Variables
variable "load_balancer_shape" {
  type        = string
  description = "The shape of the load balancer (e.g., 'flexible', '100Mbps')."
  default     = "flexible"
}

variable "load_balancer_min_bandwidth" {
  type        = number
  description = "The minimum bandwidth in Mbps for a flexible load balancer."
  default     = 10
}

variable "load_balancer_max_bandwidth" {
  type        = number
  description = "The maximum bandwidth in Mbps for a flexible load balancer."
  default     = 100
}

# Block Volume Variables
variable "block_volume_size_in_gbs" {
  type        = number
  description = "The size (in GB) of the block volume to attach to each instance."
  default     = 50
}

# LLM Configuration Variables
variable "hf_token" {
  type        = string
  description = "The Hugging Face token required to download gated models. Can be an empty string for public models."
  default     = ""
  sensitive   = true
}

variable "model_id" {
  type        = string
  description = "The Hugging Face model ID to download (e.g., 'meta-llama/Llama-3.2-3B-Instruct')."
  default     = "meta-llama/Llama-3.2-3B-Instruct"
}

# GPU Configuration Variables
variable "use_gpu" {
  type        = bool
  description = "Whether to use GPU instances (true) or CPU instances (false)."
  default     = false
}

variable "gpu_shape" {
  type        = string
  description = "GPU instance shape. Common options: VM.GPU.A10.1, VM.GPU.A10.2, VM.GPU3.1"
  default     = "VM.GPU.A10.1"
  validation {
    condition     = can(regex("^(VM\\.GPU|BM\\.GPU)", var.gpu_shape))
    error_message = "GPU shape must be a valid OCI GPU shape (VM.GPU* or BM.GPU*)."
  }
}

variable "n_gpu_layers" {
  type        = number
  description = "Number of layers to offload to GPU. -1 means offload all layers to GPU. 0 means CPU-only (useful for testing). Higher values = more GPU usage."
  default     = -1
  validation {
    condition     = var.n_gpu_layers >= -1
    error_message = "n_gpu_layers must be -1 (all layers) or a positive number."
  }
}

variable "cuda_version" {
  type        = string
  description = "CUDA version to install for GPU instances."
  default     = "12.4"
}

variable "nvidia_driver_version" {
  type        = string
  description = "NVIDIA driver version to install for GPU instances."
  default     = "550"
}