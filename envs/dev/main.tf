# Amazon Linux 2023 : AWS CLI et agent SSM preinstalles
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

# Pile web de l'equipe, meme tag en dev et en prod
module "web" {
  source = "git::https://github.com/mazighekh/terraform-aws-novasphere-web.git?ref=v1.1.1"

  environment           = var.environment
  vpc_id                = module.vpc.vpc_id
  subnet_ids            = module.vpc.public_subnets
  ami_id                = data.aws_ami.al2023.id
  instance_type         = var.instance_type
  instance_profile_name = var.instance_profile_name

  depends_on = [aws_ssm_parameter.db_password] # le secret existe avant le demarrage des instances
}
