# Configuration du serveur de production – Truitteur

Groupe « Les 4 vulnérabilités » – Debian 12 sur Azure (`truitteur.francecentral.cloudapp.azure.com`)

## Paquets installés
```bash
sudo apt update && sudo apt full-upgrade -y
sudo apt install -y unattended-upgrades iptables iptables-persistent openjdk-17-jre-headless postgresql-15 nginx certbot python3-certbot-nginx fail2ban python3-systemd
```

## SSH
`/etc/ssh/sshd_config.d/00-hardening.conf`
```
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
AllowUsers lucien deploy
```
```bash
sudo sshd -t && sudo systemctl reload ssh
```

## Mises à jour automatiques
`/etc/apt/apt.conf.d/20auto-upgrades`
```
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
```

## Pare-feu iptables
`/etc/iptables/rules.v4`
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
`/etc/iptables/rules.v6`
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
sudo iptables-apply -t 120 /etc/iptables/rules.v4
sudo ip6tables-restore < /etc/iptables/rules.v6
```

## fail2ban
`/etc/fail2ban/jail.local`
```ini
[sshd]
enabled = true
backend = systemd
maxretry = 5
bantime = 1h
```
```bash
sudo systemctl restart fail2ban
```

## PostgreSQL et compte de l'application
```bash
sudo useradd --system --home-dir /opt/truitteur --create-home --shell /usr/sbin/nologin truitteur
DBPASS=$(openssl rand -base64 24)
sudo -u postgres psql -c "CREATE ROLE truitteur LOGIN PASSWORD '$DBPASS';"
sudo -u postgres psql -c "CREATE DATABASE truitteur OWNER truitteur;"
sudo install -d -m 750 -o root -g truitteur /etc/truitteur
printf 'SPRING_DATASOURCE_URL=jdbc:postgresql://127.0.0.1:5432/truitteur\nSPRING_DATASOURCE_USERNAME=truitteur\nSPRING_DATASOURCE_PASSWORD=%s\n' "$DBPASS" | sudo tee /etc/truitteur/truitteur.env > /dev/null
sudo chown root:truitteur /etc/truitteur/truitteur.env && sudo chmod 640 /etc/truitteur/truitteur.env
unset DBPASS
```

## nginx (reverse proxy et HTTPS)
```bash
sudo certbot certonly --nginx -d truitteur.francecentral.cloudapp.azure.com
sudo sed -i 's/# server_tokens off;/server_tokens off;/' /etc/nginx/nginx.conf
```
`/etc/nginx/sites-available/truitteur`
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
sudo ln -s /etc/nginx/sites-available/truitteur /etc/nginx/sites-enabled/truitteur
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo systemctl reload nginx
```

## Service systemd
`/etc/systemd/system/truitteur.service`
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
sudo systemctl daemon-reload && sudo systemctl enable truitteur
```

## Compte de déploiement (Jenkins)
```bash
sudo adduser --disabled-password --gecos "" deploy
sudo chown deploy:truitteur /opt/truitteur && sudo chmod 750 /opt/truitteur
sudo install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
```
`/home/deploy/.ssh/authorized_keys` (600)
```
from="51.103.122.112",restrict ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINBOi3xQZExKy/bC08OAOC9bIjlZqkqRxn9kbStgYZ6H jenkins-truitteur
```
`/etc/sudoers.d/deploy` (440)
```
deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart truitteur
```
```bash
sudo visudo -cf /etc/sudoers.d/deploy
```

## Pare-feu Azure (NSG) – règles entrantes
| Priorité | Nom | Port | Source |
|----------|-----|------|--------|
| 1000 | default-allow-ssh | 22/TCP | Tous |
| 1010 | Allow-HTTP | 80/TCP | Tous |
| 1020 | Allow-HTTPS | 443/TCP | Tous |
| 65500 | DenyAllInBound | Tous | Tous |
