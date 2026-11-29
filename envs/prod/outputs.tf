output "alb_dns_name" {
  description = "URL de l'application"
  value       = module.web.alb_dns_name
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "asg_name" {
  value = module.web.asg_name
}
