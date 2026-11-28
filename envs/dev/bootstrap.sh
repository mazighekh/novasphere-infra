#!/bin/bash
# Amorcage : nginx + lecture du secret via le role IAM (aucun secret dans user_data)
apt-get update -y && apt-get install -y nginx awscli
echo "<h1>NovaSphere</h1><p>Hote : $(hostname)</p>" > /var/www/html/index.html
systemctl enable --now nginx
install -d -m 0750 /etc/novasphere
if V=$(aws ssm get-parameter --region ${region} --name /novasphere/${environment}/db_password --with-decryption --query Parameter.Value --output text); then
  umask 027; printf 'DB_PASSWORD=%s\n' "$V" > /etc/novasphere/app.conf; chmod 0640 /etc/novasphere/app.conf; echo "PREUVE ${environment} : lecture OK"; fi
aws ssm get-parameter --region ${region} --name /novasphere/prod/db_password 2>&1 | grep -o 'AccessDenied[A-Za-z]*' | sed 's/^/PREUVE prod : /'
