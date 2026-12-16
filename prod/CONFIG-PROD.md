# Configuration du serveur de production – Truitteur

Debian 12 – `truitteur.francecentral.cloudapp.azure.com`

## 1. Installation
```bash
sudo apt update
sudo apt upgrade -y
sudo apt install -y unattended-upgrades iptables iptables-persistent fail2ban python3-systemd
sudo apt install -y openjdk-17-jre-headless postgresql-15 nginx certbot python3-certbot-nginx
```

## 2. SSH
```bash
sudo nano /etc/ssh/sshd_config.d/00-hardening.conf
```
```
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
AllowUsers lucien deploy
```
```bash
sudo systemctl restart ssh
```

## 3. Mises à jour automatiques
```bash
sudo nano /etc/apt/apt.conf.d/20auto-upgrades
```
```
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
```

## 4. Pare-feu iptables
```bash
sudo nano /etc/iptables/rules.v4
```
```
*filter
:INPUT DROP [0:0]
:FORWARD DROP [0:0]
:OUTPUT DROP [0:0]
-A INPUT  -i lo -j ACCEPT
-A OUTPUT -o lo -j ACCEPT
-A INPUT  -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
-A OUTPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
-A INPUT -p tcp --dport 22  -j ACCEPT
-A INPUT -p tcp --dport 80  -j ACCEPT
-A INPUT -p tcp --dport 443 -j ACCEPT
-A OUTPUT -p tcp --dport 80  -j ACCEPT
-A OUTPUT -p tcp --dport 443 -j ACCEPT
-A OUTPUT -p udp --dport 123 -j ACCEPT
-A INPUT  -p udp --dport 68 -j ACCEPT
-A OUTPUT -p udp --dport 67 -j ACCEPT
-A OUTPUT -d 168.63.129.16   -j ACCEPT
-A OUTPUT -d 169.254.169.254 -j ACCEPT
-A INPUT -m limit --limit 5/min -j LOG --log-prefix "IPT-DROP: "
COMMIT
```
```bash
sudo nano /etc/iptables/rules.v6
```
```
*filter
:INPUT DROP [0:0]
:FORWARD DROP [0:0]
:OUTPUT DROP [0:0]
-A INPUT  -i lo -j ACCEPT
-A OUTPUT -o lo -j ACCEPT
COMMIT
```
```bash
sudo iptables-restore < /etc/iptables/rules.v4
sudo ip6tables-restore < /etc/iptables/rules.v6
sudo netfilter-persistent save
```

## 5. fail2ban
```bash
sudo nano /etc/fail2ban/jail.local
```
```
[sshd]
enabled = true
backend = systemd
maxretry = 5
bantime = 1h
```
```bash
sudo systemctl restart fail2ban
```

## 6. PostgreSQL
```bash
sudo useradd -r -m -d /opt/truitteur -s /usr/sbin/nologin truitteur
sudo -u postgres psql
```
```sql
CREATE USER truitteur WITH PASSWORD '********';
CREATE DATABASE truitteur OWNER truitteur;
\q
```
```bash
sudo mkdir /etc/truitteur
sudo nano /etc/truitteur/truitteur.env
```
```
SPRING_DATASOURCE_URL=jdbc:postgresql://127.0.0.1:5432/truitteur
SPRING_DATASOURCE_USERNAME=truitteur
SPRING_DATASOURCE_PASSWORD=********
```
```bash
sudo chown root:truitteur /etc/truitteur/truitteur.env
sudo chmod 640 /etc/truitteur/truitteur.env
```

## 7. nginx et HTTPS
```bash
sudo certbot certonly --nginx -d truitteur.francecentral.cloudapp.azure.com
sudo nano /etc/nginx/nginx.conf      # décommenter la ligne : server_tokens off;
sudo nano /etc/nginx/sites-available/truitteur
```
```nginx
server {
    listen 80;
    server_name truitteur.francecentral.cloudapp.azure.com;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl;
    server_name truitteur.francecentral.cloudapp.azure.com;

    ssl_certificate     /etc/letsencrypt/live/truitteur.francecentral.cloudapp.azure.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/truitteur.francecentral.cloudapp.azure.com/privkey.pem;
    include /etc/letsencrypt/options-ssl-nginx.conf;

    add_header Strict-Transport-Security "max-age=31536000" always;

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```
```bash
sudo ln -s /etc/nginx/sites-available/truitteur /etc/nginx/sites-enabled/
sudo rm /etc/nginx/sites-enabled/default
sudo nginx -t
sudo systemctl reload nginx
```

## 8. Service systemd
```bash
sudo nano /etc/systemd/system/truitteur.service
```
```ini
[Unit]
Description=Truitteur (application Spring Boot)
After=network-online.target postgresql.service
Requires=postgresql.service

[Service]
User=truitteur
Group=truitteur
EnvironmentFile=/etc/truitteur/truitteur.env
Environment=SERVER_ADDRESS=127.0.0.1
Environment=SERVER_PORT=8080
ExecStart=/usr/bin/java -jar /opt/truitteur/truitteur.jar
Restart=on-failure
RestartSec=5
StateDirectory=truitteur
WorkingDirectory=/var/lib/truitteur
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true

[Install]
WantedBy=multi-user.target
```
```bash
sudo systemctl daemon-reload
sudo systemctl enable truitteur
```

## 9. Compte de déploiement (Jenkins)
```bash
sudo useradd -m -s /bin/bash deploy
sudo chown deploy:truitteur /opt/truitteur
sudo chmod 750 /opt/truitteur
sudo mkdir /home/deploy/.ssh
sudo nano /home/deploy/.ssh/authorized_keys
```
```
from="51.103.122.112",restrict ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINBOi3xQZExKy/bC08OAOC9bIjlZqkqRxn9kbStgYZ6H jenkins-truitteur
```
```bash
sudo chown -R deploy:deploy /home/deploy/.ssh
sudo chmod 700 /home/deploy/.ssh
sudo chmod 600 /home/deploy/.ssh/authorized_keys
sudo visudo -f /etc/sudoers.d/deploy
```
```
deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart truitteur
```

## 10. Pare-feu Azure (NSG)
| Nom | Port | Source |
|-----|------|--------|
| default-allow-ssh | 22 | Tous |
| Allow-HTTP | 80 | Tous |
| Allow-HTTPS | 443 | Tous |

## Sources

**SSH**
- Linuxize, « SSH Hardening Guide: Best Practices for Linux Servers ». https://linuxize.com/post/ssh-hardening-best-practices/
- Virtua.cloud, « SSH Hardening on a Linux VPS: Complete sshd_config Security Guide ». https://www.virtua.cloud/learn/en/tutorials/ssh-security-config-linux-vps
- Debian, « sshd_config(5) », *Debian Manpages*. https://manpages.debian.org/sshd_config

**Mises à jour automatiques**
- Debian, « PeriodicUpdates », *Debian Wiki*. https://wiki.debian.org/PeriodicUpdates
- Canonical, « Automatic updates », *Ubuntu Server documentation*. https://documentation.ubuntu.com/server/how-to/software/automatic-updates

**Pare-feu iptables**
- Debian, « iptables », *Debian Wiki*. https://wiki.debian.org/iptables
- UpCloud, « How to configure iptables on Debian ». https://upcloud.com/community/tutorials/configure-iptables-debian/
- Microsoft, « What is IP address 168.63.129.16? », *Microsoft Learn*. https://learn.microsoft.com/azure/virtual-network/what-is-ip-address-168-63-129-16

**fail2ban**
- HowtoForge, « Using fail2ban on Debian 12 ». https://www.howtoforge.com/using-fail2ban-on-debian-12/
- fail2ban, « fail2ban does not start on some debian/ubuntu systems – backend should probably be set to systemd », issue #3292, *GitHub*. https://github.com/fail2ban/fail2ban/issues/3292

**PostgreSQL**
- Debian, « PostgreSql », *Debian Wiki*. https://wiki.debian.org/PostgreSql
- IONOS, « How to install PostgreSQL on Debian 13 », *Digital Guide*. https://www.ionos.com/digitalguide/server/configuration/how-to-install-postgresql-on-debian-13/

**nginx et HTTPS**
- F5 NGINX, « NGINX Reverse Proxy », *NGINX Documentation*. https://docs.nginx.com/nginx/admin-guide/web-server/reverse-proxy/
- DigitalOcean, « How To Configure Nginx as a Reverse Proxy ». https://www.digitalocean.com/community/tutorials/how-to-configure-nginx-as-a-reverse-proxy
- DigitalOcean, « How To Secure Nginx with Let's Encrypt on Debian 11 ». https://www.digitalocean.com/community/tutorials/how-to-secure-nginx-with-let-s-encrypt-on-debian-11

**Service systemd**
- Spring, « Installing Spring Boot Applications », *Spring Boot Reference Documentation*. https://docs.spring.io/spring-boot/how-to/deployment/installing.html

**Compte de déploiement**
- S. Willison, « Enabling a user to execute a specific command as root without a password », *TIL*. https://til.simonwillison.net/linux/allow-sudo-without-password-specific-command
- OpenBSD, « sshd(8) – AUTHORIZED_KEYS FILE FORMAT », *OpenBSD manual pages*. https://man.openbsd.org/sshd

**Pare-feu Azure (NSG)**
- Microsoft, « Create network security group rules », *Microsoft Learn*. https://learn.microsoft.com/training/modules/configure-network-security-groups/5-create-network-security-groups-rules
