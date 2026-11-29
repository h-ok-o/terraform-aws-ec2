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

variable "secret_parameter_path" {
  description = "Chemin Parameter Store du secret de l'environnement, ex. /novasphere/dev/calendar-api-key. Ce n'est pas un secret."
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

variable "aws_region" {
  description = "Région AWS, passée au script d'amorçage pour l'appel Parameter Store."
  type        = string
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

variable "secret_version" {
  description = "Version du secret (DB_PASSWORD_VERSION). Un changement crée une nouvelle version du Launch Template et déclenche un rolling refresh de l'ASG."
  type        = number
  default     = 1

  validation {
    condition     = var.secret_version >= 1 && floor(var.secret_version) == var.secret_version
    error_message = "secret_version doit être un entier positif."
  }
}
