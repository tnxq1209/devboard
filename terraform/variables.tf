variable "region" {
  description = "AWS region for DevBoard infrastructure."
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "Name of the EKS cluster."
  type        = string
  default     = "devboard-eks"
}

variable "kubernetes_version" {
  description = "Kubernetes version for EKS."
  type        = string
  default     = "1.36"
}

variable "node_instance_types" {
  description = "EC2 instance types for the EKS managed node group."
  type        = list(string)
  default     = ["m7i-flex.large"]
}

variable "node_desired_size" {
  description = "Desired number of EKS worker nodes."
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Minimum number of EKS worker nodes."
  type        = number
  default     = 1
}

variable "node_max_size" {
  description = "Maximum number of EKS worker nodes."
  type        = number
  default     = 4
}

variable "node_disk_size" {
  description = "Root volume per node, GiB. 30 rather than 20: Ollama's ~1.3 GB model plus three app images plus the ArgoCD/ESO/Envoy control planes get close to disk-pressure eviction on 20."
  type        = number
  default     = 30
}

variable "vpc_cidr" {
  description = "CIDR block for the DevBoard VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "eks_public_access_cidrs" {
  description = "CIDR blocks allowed to access the public EKS API endpoint."
  type        = list(string)

  validation {
    condition = length(var.eks_public_access_cidrs) > 0 && alltrue([
      for cidr in var.eks_public_access_cidrs :
      can(cidrhost(cidr, 0))
    ])
    error_message = "Provide at least one valid CIDR block."
  }
}
