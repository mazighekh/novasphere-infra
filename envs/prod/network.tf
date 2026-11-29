# Reseau sur deux zones, module public du registre, sans NAT Gateway
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = "novasphere-${var.environment}"
  cidr = "10.0.0.0/16"

  azs            = ["us-east-1a", "us-east-1b"]
  public_subnets = ["10.0.1.0/24", "10.0.2.0/24"]

  enable_nat_gateway      = false # facturee a l'heure : les instances sortent par l'Internet Gateway
  map_public_ip_on_launch = true  # sans IP publique, pas d'acces aux paquets ni a Parameter Store
}
