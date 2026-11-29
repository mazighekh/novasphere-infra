variable "aws_region" {
  description = "Region AWS (le Learner Lab impose us-east-1)"
  type        = string
  default     = "us-east-1"
}

variable "owner" {
  description = "Trigramme du responsable, pour les tags"
  type        = string

  validation {
    condition     = can(regex("^[a-z]{3}$", var.owner))
    error_message = "owner doit etre un trigramme de 3 lettres minuscules."
  }
}

variable "environment" {
  description = "Environnement cible"
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment doit valoir dev ou prod."
  }
}

variable "instance_type" {
  description = "Type des instances de la pile web"
  type        = string
  default     = "t3.micro"
}

variable "instance_profile_name" {
  description = "Profil d'instance (LabInstanceProfile impose par le Learner Lab)"
  type        = string
  default     = "LabInstanceProfile"
}

variable "db_password" {
  description = "Mot de passe applicatif, fourni par TF_VAR_db_password (jamais de valeur par defaut)"
  type        = string
  ephemeral   = true
}
