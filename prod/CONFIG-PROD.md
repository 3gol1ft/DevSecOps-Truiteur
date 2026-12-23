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
CREATE DATABASE db_authentication OWNER truitteur;
CREATE DATABASE db_post OWNER truitteur;
\q
```
```bash
sudo mkdir /etc/truitteur
sudo nano /etc/truitteur/authentication.env
```
```
SPRING_DATASOURCE_URL=jdbc:postgresql://127.0.0.1:5432/db_authentication
SPRING_DATASOURCE_USERNAME=truitteur
SPRING_DATASOURCE_PASSWORD=********
```
```bash
sudo nano /etc/truitteur/post.env
```
```
SPRING_DATASOURCE_URL=jdbc:postgresql://127.0.0.1:5432/db_post
SPRING_DATASOURCE_USERNAME=truitteur
SPRING_DATASOURCE_PASSWORD=********
```
```bash
sudo sh -c 'chown root:truitteur /etc/truitteur/*.env && chmod 640 /etc/truitteur/*.env'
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

    root /var/www/truitteur;
    index index.html;

    location / {
        try_files $uri $uri/ /index.html;
    }

    location /authentication/ {
        proxy_pass http://127.0.0.1:8080;
        include proxy_params;
    }

    location /post/ {
        proxy_pass http://127.0.0.1:8080;
        include proxy_params;
    }
}
```
```bash
sudo ln -s /etc/nginx/sites-available/truitteur /etc/nginx/sites-enabled/
sudo rm /etc/nginx/sites-enabled/default
sudo nginx -t
sudo systemctl reload nginx
```

## 8. Services systemd
```bash
sudo nano /etc/systemd/system/truitteur@.service
```
```ini
[Unit]
Description=Truitteur - %i
After=network-online.target postgresql.service

[Service]
User=truitteur
Group=truitteur
EnvironmentFile=-/etc/truitteur/%i.env
Environment=SERVER_ADDRESS=127.0.0.1
Environment=EUREKA_INSTANCE_IPADDRESS=127.0.0.1
ExecStart=/usr/bin/java -Xmx384m -jar /opt/truitteur/%i.jar
Restart=on-failure
RestartSec=10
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
sudo systemctl enable truitteur@registry truitteur@gateway truitteur@authentication truitteur@post
```

## 9. Compte de déploiement (Jenkins)
```bash
sudo useradd -m -s /bin/bash deploy
sudo chown deploy:truitteur /opt/truitteur
sudo chmod 750 /opt/truitteur
sudo mkdir /var/www/truitteur
sudo chown deploy:deploy /var/www/truitteur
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
deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart truitteur@registry, /usr/bin/systemctl restart truitteur@gateway, /usr/bin/systemctl restart truitteur@authentication, /usr/bin/systemctl restart truitteur@post
```

## 10. Pare-feu Azure (NSG)
| Nom | Port | Source |
|-----|------|--------|
| default-allow-ssh | 22 | Tous |
| Allow-HTTP | 80 | Tous |
| Allow-HTTPS | 443 | Tous |

## Sources
- Virtua.cloud, « SSH Hardening on a Linux VPS: Complete sshd_config Security Guide ». https://www.virtua.cloud/learn/en/tutorials/ssh-security-config-linux-vps
- Microsoft, « What is IP address 168.63.129.16? », *Microsoft Learn*. https://learn.microsoft.com/azure/virtual-network/what-is-ip-address-168-63-129-16
- DigitalOcean, « How To Configure Nginx as a Reverse Proxy ». https://www.digitalocean.com/community/tutorials/how-to-configure-nginx-as-a-reverse-proxy
