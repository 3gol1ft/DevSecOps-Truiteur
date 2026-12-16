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

# 4. Java 17 et PostgreSQL 15
apt install -y openjdk-17-jre-headless postgresql-15
