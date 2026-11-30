variable "environment" {
  description = "Nom de l'environnement (dev ou prod)."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment doit valoir \"dev\" ou \"prod\"."
  }
}

variable "vpc_id" {
  description = "ID du VPC dans lequel déployer la pile web."
  type        = string
}

variable "subnet_ids" {
  description = "Sous-réseaux publics (au moins 2, sur deux zones) pour l'ALB et l'ASG."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "Il faut au moins deux sous-réseaux (deux zones de disponibilité)."
  }
}

variable "ami_id" {
  description = "AMI Amazon Linux 2023 (variante standard, avec l'agent SSM)."
  type        = string
}

variable "instance_type" {
  description = "Type d'instance EC2."
  type        = string
  default     = "t3.micro"
}

variable "instance_profile_name" {
  description = "Profil d'instance IAM (LabInstanceProfile dans le Learner Lab)."
  type        = string
}

variable "asg_min_size" {
  description = "Nombre minimum d'instances (socle : 2)."
  type        = number
  default     = 2

  validation {
    condition     = var.asg_min_size >= 2
    error_message = "Le socle impose au moins 2 instances."
  }
}

variable "asg_max_size" {
  description = "Nombre maximum d'instances."
  type        = number
  default     = 3
}

variable "root_device_name" {
  description = "Nom du périphérique racine de l'AMI (data.aws_ami.*.root_device_name), pour chiffrer le bon volume."
  type        = string
}

variable "root_volume_size" {
  description = "Taille du volume racine gp3 chiffré, en Gio (AL2023 : 8 minimum)."
  type        = number
  default     = 8

  validation {
    condition     = var.root_volume_size >= 8
    error_message = "Le volume racine doit faire au moins 8 Gio (taille du snapshot AL2023)."
  }
}

variable "health_check_type" {
  description = "Type de health check de l'ASG : ELB (remplace les instances jugées en échec par l'ALB) ou EC2."
  type        = string
  default     = "ELB"

  validation {
    condition     = contains(["ELB", "EC2"], var.health_check_type)
    error_message = "health_check_type doit valoir \"ELB\" ou \"EC2\"."
  }
}

variable "health_check_grace_period" {
  description = "Délai (s) avant le premier health check d'une nouvelle instance. Sans user_data, il doit couvrir le démarrage, l'enregistrement SSM et le passage d'Ansible."
  type        = number
  default     = 600
}

variable "certificate_body" {
  description = "Certificat PEM de l'ALB (public), ex. tls_self_signed_cert.*.cert_pem."
  type        = string
}

variable "certificate_chain" {
  description = "Chaîne de certification PEM (null pour un certificat auto-signé)."
  type        = string
  default     = null
}

variable "certificate_private_key" {
  description = "Clé privée PEM du certificat. Éphémère : jamais dans le plan ni dans le state (ex. ephemeral.tls_private_key.*.private_key_pem)."
  type        = string
  sensitive   = true
  ephemeral   = true
}

variable "certificate_version" {
  description = "Compteur de rotation de la clé privée (private_key_wo_version) : à incrémenter avec la clé, Terraform ne la mémorise pas."
  type        = number
  default     = 1

  validation {
    condition     = var.certificate_version >= 1 && floor(var.certificate_version) == var.certificate_version
    error_message = "certificate_version doit être un entier positif."
  }
}

variable "ssl_policy" {
  description = "Politique TLS du listener HTTPS."
  type        = string
  default     = "ELBSecurityPolicy-TLS13-1-2-2021-06"
}
