#!/usr/bin/env bash
# Configuration du serveur de production (Debian 12), à lancer depuis le dossier prod/ :
#   sudo bash setup-prod.sh
set -e
cd "$(dirname "$0")"

# 1. Mises à jour
apt update && apt full-upgrade -y
apt install -y unattended-upgrades
cp apt/20auto-upgrades /etc/apt/apt.conf.d/20auto-upgrades

# 2. SSH
cp ssh/00-hardening.conf /etc/ssh/sshd_config.d/00-hardening.conf
sshd -t && systemctl reload ssh

# 3. Pare-feu (annulé automatiquement sans confirmation sous 120 s)
apt install -y iptables iptables-persistent
cp iptables/rules.v4 iptables/rules.v6 /etc/iptables/
iptables-apply -t 120 /etc/iptables/rules.v4
ip6tables-restore < /etc/iptables/rules.v6

# 4. Java 17 et PostgreSQL 15 (le compte truitteur et les bases : voir README, étape 3)
apt install -y openjdk-17-jre-headless postgresql-15

# 5. nginx et HTTPS (nécessite le nom DNS Azure et le port 443 ouvert dans le NSG)
apt install -y nginx certbot python3-certbot-nginx
sed -i 's/# server_tokens off;/server_tokens off;/' /etc/nginx/nginx.conf
certbot certonly --nginx -d truitteur.francecentral.cloudapp.azure.com --agree-tos -m lucien.popa@edu.esiee.fr --no-eff-email
cp nginx/truitteur /etc/nginx/sites-available/truitteur
ln -sf /etc/nginx/sites-available/truitteur /etc/nginx/sites-enabled/truitteur
rm -f /etc/nginx/sites-enabled/default
nginx -t && systemctl reload nginx

# 6. Services systemd de l'application (un par microservice)
cp systemd/truitteur@.service /etc/systemd/system/truitteur@.service
systemctl daemon-reload
systemctl enable truitteur@registry truitteur@gateway truitteur@authentication truitteur@post

# 7. Compte de déploiement (utilisé par Jenkins)
adduser --disabled-password --gecos "" deploy
chown deploy:truitteur /opt/truitteur && chmod 750 /opt/truitteur
mkdir -p /var/www/truitteur && chown deploy:deploy /var/www/truitteur
install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
grep -v '^#' deploy/authorized_keys > /home/deploy/.ssh/authorized_keys
chown deploy:deploy /home/deploy/.ssh/authorized_keys && chmod 600 /home/deploy/.ssh/authorized_keys
grep -v '^#' deploy/sudoers-deploy > /etc/sudoers.d/deploy
chmod 440 /etc/sudoers.d/deploy && visudo -cf /etc/sudoers.d/deploy
