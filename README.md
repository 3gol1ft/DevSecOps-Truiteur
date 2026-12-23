# DevSecOps – Truitteur

Projet de l'unité CYB_4201A (ESIEE Paris) : sécuriser toute la chaîne de développement de **Truitteur**, une application à exposer sur le web : quatre microservices Java 17 / Spring Boot et un site Angular.

Ce README sert de **journal de bord** : chaque étape réalisée y est décrite (ce qu'on a fait, pourquoi, les fichiers modifiés, les problèmes rencontrés). Il sert de base à la rédaction du rapport final (rendu prévu le 21/01, à confirmer).

## Équipe : Les 4 vulnérabilités

| Membre | Rôle principal |
|--------|----------------|
| Lucas (capitaine) | Coordination, rapport, schémas, appui Sec |
| Lucien | Ops – serveurs de production et CI/CD (SSH, iptables, installation des services) ; héberge la VM prod |
| Ayoub | Dev – configuration Jenkins / Nexus / SonarQube et pipeline ; héberge la VM CI/CD |
| Steven | Sec – analyse SonarQube, tests OWASP, rapport de failles |

Tout le monde doit comprendre l'ensemble du projet (QCM final et rapport commun) : chaque étape est expliquée dans le journal ci-dessous.

## Méthode de travail

- Toujours faire `git pull` avant de modifier un fichier, puis un commit par étape avec un message clair.
- Chaque étape terminée est documentée dans le **Journal de bord** : objectif, commandes, fichiers modifiés, problèmes rencontrés, captures.
- Les fichiers de configuration finaux sont rangés dans `prod/`, `cicd/` ou `pipeline/` : ils permettent de réinstaller un serveur rapidement si quelque chose casse.
- Sauvegardes : ce dépôt (configs et scripts de réinstallation) et une copie locale ; snapshots des disques Azure aux étapes majeures si les crédits le permettent.
- Les VM Azure sont **éteintes après chaque séance** pour économiser les crédits.

## Architecture

| VM | Rôle | Services |
|----|------|----------|
| `prod` | Production | SSH, iptables, JRE 17, PostgreSQL 15, nginx (site Angular + reverse proxy), 4 microservices lancés par systemd |
| `cicd` | Intégration / livraison continue | SSH, iptables, Jenkins, SonarQube, Nexus 3, Maven, JDK 17, Node.js, git, nginx (reverse proxy) |

Hébergement : Azure for Students (une VM par compte étudiant), Debian 12. Détails : voir l'étape 0.

_Schéma d'architecture à ajouter._

## Organisation du dépôt

| Dossier | Contenu |
|---------|---------|
| `prod/` | Fichiers de configuration du serveur de production ; résumé complet dans [`prod/CONFIG-PROD.md`](prod/CONFIG-PROD.md) |
| `cicd/` | Fichiers de configuration du serveur CI/CD (Jenkins, SonarQube, Nexus, nginx…) |
| `pipeline/` | Jenkinsfile et scripts de déploiement |
| `sec/` | Rapports d'analyse, liste et priorisation des failles |
| `captures/` | Captures d'écran pour le rapport (nommées `NN-etape-description.png`) |

⚠️ Aucun secret (clé privée, mot de passe, token) ne doit être commité.

## Tableau d'avancement

| Étape | Statut | Responsable |
|-------|--------|-------------|
| SSH | Validé (prod et CI/CD) | Lucien · Ayoub |
| Iptables | Validé (prod et CI/CD) | Lucien · Ayoub |
| Prod | Terminée, application en ligne | Lucien |
| Serveur CI/CD | Terminé (SSH, pare-feu, Java, Node.js, Jenkins, nginx/HTTPS, SonarQube et Nexus reliés à Jenkins) | Ayoub |
| Jenkins | Terminé (accessible en HTTPS, relié à SonarQube, Nexus, au GitLab du code et à la prod) | Ayoub |
| Sonar | En cours (installé et accessible en HTTPS sous /sonar, mot de passe admin changé, jeton d'analyse créé et relié à Jenkins ; projet à créer) | Ayoub |
| Nexus | En cours (installé et accessible en HTTPS sous /nexus, mot de passe admin changé, accès anonyme désactivé, compte Jenkins créé et relié à Jenkins ; mots de passe à revoir avant la prod) | Ayoub |
| Pipeline | Validé (premier passage complet réussi le 23/12) | Ayoub · Lucien |
| Analyse | À faire | Steven / Lucas |
| Déploiement | Validé (automatique, par la pipeline) | Ayoub · Lucien |

Statuts possibles : À faire · Commencé · En cours · À faire vérifier · Validé · Terminé

## Journal de bord

### Étape 0 – Hébergement et système

#### Ce dont on a besoin
Deux serveurs Linux sans interface graphique, accessibles depuis Internet :

| VM | Rôle | Taille | Compte Azure |
|----|------|--------|--------------|
| `truitteur-prod` | Production | 2 vCPU, 8 Go de RAM (Standard_D2as_v7), disque 64 Go | Lucien |
| `truitteur-cicd` | CI/CD (Jenkins, SonarQube, Nexus) | 2 vCPU, 16 Go de RAM (Standard_E2as_v7), disque 64 Go | Ayoub |

La VM CI/CD a plus de mémoire, car SonarQube et Nexus en consomment beaucoup.

#### Pourquoi Azure for Students
| Plateforme | Offre | Limites pour notre projet |
|------------|-------|---------------------------|
| **Azure for Students** | 100 $ de crédits par étudiant sur 12 mois, **sans carte bancaire** [1] | Crédits limités : il faut éteindre les VM quand on ne travaille pas |
| AWS / Google Cloud | Petites VM gratuites (≈1 Go de RAM) | Trop petit pour Jenkins + SonarQube + Nexus, carte bancaire obligatoire |

- **Aucun risque de facturation** : sans carte bancaire, l'abonnement est simplement désactivé quand les crédits sont épuisés [1] ;
- **Une VM par compte** : la prod est sur le compte de Lucien et la CI/CD sur celui d'Ayoub ;
- Les VM sont **arrêtées depuis le portail** à la fin de chaque séance (état « Arrêté (libéré) » : le calcul n'est plus facturé), et un **arrêt automatique** est programmé chaque soir à 23 h.

#### Les contraintes des abonnements étudiants
- Les déploiements sont limités à **5 régions** (stratégie Azure *Allowed resource deployment regions*) : nous avons choisi **France Central** ;
- Le quota est de 6 cœurs par région, plus 3 cœurs pour les VM **Spot** ;
- Les seules tailles de VM disponibles (génération v7) ont un quota standard de 0.

Nous utilisons donc des **VM Spot** : elles utilisent la capacité inutilisée d'Azure, à prix réduit, et passent par le quota Spot. Azure peut reprendre une VM Spot s'il a besoin de la place : avec la politique *Deallocate*, elle est seulement arrêtée et son disque est conservé, il suffit de la redémarrer.

#### Création de la VM de production
La VM a été créée depuis Azure Cloud Shell :
```bash
az group create -n rg-truitteur-francecentral -l francecentral
az vm create -g rg-truitteur-francecentral -n truitteur-prod -l francecentral \
  --image Debian:debian-12:12-gen2:latest --size Standard_D2as_v7 \
  --priority Spot --eviction-policy Deallocate --max-price -1 \
  --admin-username lucien --ssh-key-values "<clé publique>" \
  --os-disk-size-gb 64 --storage-sku StandardSSD_LRS --nsg-rule SSH
az vm auto-shutdown -g rg-truitteur-francecentral -n truitteur-prod --time 2200
```
- La connexion se fait **uniquement par clé SSH** (ed25519 protégée par une passphrase) : aucun mot de passe n'est défini ;
- `--nsg-rule SSH` crée le pare-feu Azure de la VM (NSG) avec seulement le port 22 ouvert ;
- `--time 2200` : arrêt automatique à 22 h UTC, soit 23 h à Paris.

Vérification :
```
prod$ cat /etc/os-release && free -h && df -h /
PRETTY_NAME="Debian GNU/Linux 12 (bookworm)"
               total        used        free
Mem:           7.8Gi       404Mi       7.4Gi
Filesystem      Size  Used Avail Use% Mounted on
/dev/nvme0n1p1   63G  700M   60G   2% /
```

![VM truitteur-prod dans le portail Azure](captures/06-azure-vm-prod.png)

Script : [`prod/creer-vm-azure.sh`](prod/creer-vm-azure.sh).

#### Création de la VM CI/CD

J’ai créé la VM CI/CD sur Azure for Students, en France Central. Elle tourne sous Debian 12 sur une instance Spot avec 2 vCPU, 16 Gio de RAM et un SSD de 64 Gio.

J’ai configuré l’accès par clé SSH et limité le port 22 à mon adresse IP dans Azure. J’ai testé la connexion depuis PowerShell et j’ai pu ouvrir un terminal sur la VM. Après le test, j’ai arrêté la VM depuis Azure pour économiser les crédits.

![Test de connexion SSH à la VM CI/CD](captures/08-ssh-cicd-verification.png)

La prochaine étape sera de vérifier les réglages SSH sur Debian, puis de configurer iptables.

#### Pourquoi Debian 12, sans interface graphique
- Debian 12 fournit directement **OpenJDK 17** et **PostgreSQL 15**, les versions demandées par le sujet, sans dépôt externe ;
- Elle reçoit les correctifs de sécurité jusqu'au 30 juin 2028 (support LTS) [1] ;
- Sans interface graphique : moins de paquets, donc moins de failles possibles, et tout se fait en SSH.

### Étape 1 – Accès SSH (serveur de production)

**Ce que demande le sujet :** pas d'accès au compte root, pas de mot de passe, connexion par clé SSH.

#### Configuration
Plutôt que de modifier `/etc/ssh/sshd_config`, nous avons ajouté nos réglages dans un fichier à part, lu en premier :

`/etc/ssh/sshd_config.d/00-hardening.conf`
```
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
AllowUsers lucien deploy
```
| Ligne | Rôle |
|-------|------|
| `PermitRootLogin no` | Personne ne peut se connecter directement en root : on se connecte avec son compte, puis on utilise `sudo` |
| `PasswordAuthentication no` | Les mots de passe sont refusés : impossible de deviner un mot de passe par force brute |
| `PubkeyAuthentication yes` | Seule la connexion par clé SSH est acceptée |
| `AllowUsers lucien deploy` | Seuls ces deux comptes peuvent se connecter (`deploy` sert aux livraisons depuis Jenkins) |

Application :
```bash
sudo sshd -t && sudo systemctl reload ssh
```
`sshd -t` vérifie la syntaxe avant d'appliquer, et `reload` ne coupe pas les sessions ouvertes. Pendant les tests, nous avons gardé une session ouverte pour ne pas perdre l'accès en cas d'erreur.

Côté poste, un raccourci dans `~/.ssh/config` permet de se connecter avec `ssh prod` :
```
Host prod
    HostName 20.43.58.60
    User lucien
    IdentityFile ~/.ssh/truitteur
```

#### Tests
| Test (depuis le poste) | Résultat attendu | Résultat |
|------------------------|------------------|----------|
| `ssh prod` (clé + passphrase) | Connexion | ✅ |
| `ssh -o PubkeyAuthentication=no prod` | Refus | ✅ `Permission denied (publickey)` |
| `ssh root@20.43.58.60` | Refus | ✅ `Permission denied (publickey)` |

![Connexion par mot de passe refusée](captures/08-ssh-test-mot-de-passe-refuse.png)
![Connexion root refusée](captures/09-ssh-test-root-refuse.png)

#### Une clé par poste
Pour travailler depuis un second ordinateur, nous n'avons pas copié la clé privée : une nouvelle clé a été créée sur ce poste, et seule sa partie publique a été ajoutée à la VM. Sans accès SSH depuis ce poste, l'ajout s'est fait depuis le portail Azure (*VM → Opérations → Exécuter une commande*) :
```bash
echo 'ssh-ed25519 AAAA... lucien-fedora' >> /home/lucien/.ssh/authorized_keys
```
Si un poste est perdu, il suffit de supprimer sa ligne dans `authorized_keys`.

![Ajout de la clé via « Exécuter une commande »](captures/26-azure-run-command-ajout-cle-fedora.png)

#### Mises à jour de sécurité automatiques
```bash
sudo apt install -y unattended-upgrades
```
`/etc/apt/apt.conf.d/20auto-upgrades`
```
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
```
Les correctifs de sécurité Debian sont installés automatiquement chaque jour.

Fichiers : [`prod/ssh/00-hardening.conf`](prod/ssh/00-hardening.conf), [`prod/apt/20auto-upgrades`](prod/apt/20auto-upgrades).

Sources : [9], [10], [11], [12], [13].

### Étape 2 – Pare-feu iptables (serveur de production)

**Ce que demande le sujet :** un pare-feu le moins permissif possible : tout en DROP, et on n'autorise en entrée et en sortie que ce dont on a besoin.

#### Règles
`/etc/iptables/rules.v4`
```
*filter
# Tout est bloqué par défaut
:INPUT DROP [0:0]
:FORWARD DROP [0:0]
:OUTPUT DROP [0:0]

# Trafic local et réponses aux connexions autorisées
-A INPUT  -i lo -j ACCEPT
-A OUTPUT -o lo -j ACCEPT
-A INPUT  -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
-A OUTPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT

# Entrée : SSH, HTTP, HTTPS
-A INPUT -p tcp --dport 22  -j ACCEPT
-A INPUT -p tcp --dport 80  -j ACCEPT
-A INPUT -p tcp --dport 443 -j ACCEPT

# Sortie : mises à jour (HTTP/HTTPS) et heure (NTP)
-A OUTPUT -p tcp --dport 80  -j ACCEPT
-A OUTPUT -p tcp --dport 443 -j ACCEPT
-A OUTPUT -p udp --dport 123 -j ACCEPT

# Services Azure : DHCP, agent + DNS (168.63.129.16), métadonnées
-A INPUT  -p udp --dport 68 -j ACCEPT
-A OUTPUT -p udp --dport 67 -j ACCEPT
-A OUTPUT -d 168.63.129.16   -j ACCEPT
-A OUTPUT -d 169.254.169.254 -j ACCEPT
COMMIT
```
| Règle | Pourquoi |
|-------|----------|
| Politiques `DROP` | Tout ce qui n'est pas explicitement autorisé est bloqué, en entrée **et** en sortie |
| `lo` | Communication interne à la VM : nginx ↔ application, application ↔ PostgreSQL |
| `ESTABLISHED,RELATED` | Laisse passer les réponses aux connexions autorisées (pare-feu « à états ») |
| Entrée 22, 80, 443 | Administration (SSH) et site web (nginx) |
| Sortie 80, 443 | Téléchargement des mises à jour avec `apt` |
| Sortie 123 (UDP) | Synchronisation de l'heure |
| Services Azure | Sans eux, la VM ne renouvelle plus son adresse réseau (DHCP), n'a plus de DNS et l'agent Azure ne fonctionne plus |

Filtrer aussi la **sortie** limite ce qu'un attaquant pourrait faire s'il prenait le contrôle de l'application : il ne peut pas ouvrir de connexion vers un port quelconque.

L'IPv6 n'est pas utilisé : `/etc/iptables/rules.v6` bloque tout sauf le trafic local.

#### Application
```bash
sudo apt install -y iptables iptables-persistent
sudo iptables-apply -t 120 /etc/iptables/rules.v4
sudo ip6tables-restore < /etc/iptables/rules.v6
```
- `iptables-persistent` recharge les règles à chaque démarrage ;
- `iptables-apply` applique les règles puis demande de confirmer, depuis une **nouvelle** connexion SSH, que l'accès fonctionne toujours. Sans confirmation sous 120 secondes, les anciennes règles sont remises automatiquement : impossible de se bloquer dehors.

#### Tests
```
prod$ sudo iptables -S | head -4
-P INPUT DROP
-P FORWARD DROP
-P OUTPUT DROP
-A INPUT -i lo -j ACCEPT

prod$ sudo apt update 2>&1 | tail -1
38 packages can be upgraded. Run 'apt list --upgradable' to see them.

prod$ curl -sI https://deb.debian.org | head -1
HTTP/2 200

prod$ timeout 5 bash -c 'echo > /dev/tcp/1.1.1.1/22' && echo "OUVERT (anormal)" || echo "BLOQUE (normal)"
BLOQUE (normal)
```
Les mises à jour passent, et une connexion sortante vers un port non autorisé (ici SSH vers une autre machine) est bloquée.

#### Le pare-feu Azure (NSG)
Devant la VM, le NSG d'Azure filtre aussi les connexions entrantes. Seuls les ports 22, 80 et 443 y sont ouverts. Avec iptables, cela fait deux pare-feu successifs : si l'un est mal configuré, l'autre protège encore la machine.

![Règle NSG Allow-HTTP](captures/12-nsg-regle-allow-http.png)

Fichiers : [`prod/iptables/rules.v4`](prod/iptables/rules.v4), [`prod/iptables/rules.v6`](prod/iptables/rules.v6).

Sources : [14], [15], [16], [27].

### Étape 3 – Java 17 et PostgreSQL 15 (serveur de production)

**Ce que demande le sujet :** une JRE Java 17 et un serveur PostgreSQL 15.

Truitteur est découpé en **quatre microservices** Spring Boot, plus un site **Angular** :

| Service | Port (local) | Rôle | Base de données |
|---------|--------------|------|-----------------|
| `registry` | 8761 | Annuaire (Eureka) : chaque service s'y inscrit pour que les autres le trouvent | – |
| `gateway` | 8080 | Porte d'entrée de l'API : envoie `/authentication/…` et `/post/…` au bon service | – |
| `authentication` | 8085 | Comptes et connexion | `db_authentication` |
| `post` | 8189 | Messages | `db_post` |
| `angular-front` | – | Le site affiché dans le navigateur (fichiers statiques servis par nginx) | – |

#### Installation
```bash
sudo apt install -y openjdk-17-jre-headless postgresql-15
```
- **JRE** et pas JDK : la prod n'a besoin que d'**exécuter** l'application. La compilation se fait sur la CI/CD ;
- **headless** : sans bibliothèques graphiques, inutiles sur un serveur.

```
prod$ java -version
openjdk version "17.0.21.1" 2026-11-17
prod$ psql --version
psql (PostgreSQL) 15.20 (Debian 15.20-0+deb12u1)
```

#### Compte et base de l'application
```bash
# Compte système qui fera tourner l'application (aucune connexion possible)
sudo useradd --system --home-dir /opt/truitteur --create-home --shell /usr/sbin/nologin truitteur

# Un compte PostgreSQL avec un mot de passe aléatoire, propriétaire des deux bases
DBPASS=$(openssl rand -base64 24)
sudo -u postgres psql -c "CREATE ROLE truitteur LOGIN PASSWORD '$DBPASS';"
sudo -u postgres psql -c "CREATE DATABASE db_authentication OWNER truitteur;"
sudo -u postgres psql -c "CREATE DATABASE db_post OWNER truitteur;"

# Un fichier par service, lisible uniquement par root et l'application
sudo install -d -m 750 -o root -g truitteur /etc/truitteur
for db in authentication post; do
  printf 'SPRING_DATASOURCE_URL=jdbc:postgresql://127.0.0.1:5432/db_%s\nSPRING_DATASOURCE_USERNAME=truitteur\nSPRING_DATASOURCE_PASSWORD=%s\n' "$db" "$DBPASS" | sudo tee /etc/truitteur/$db.env > /dev/null
done
sudo sh -c 'chown root:truitteur /etc/truitteur/*.env && chmod 640 /etc/truitteur/*.env'
unset DBPASS
```
Les tables sont créées automatiquement par les services au premier démarrage (Liquibase).

Le code source contient des identifiants écrits en dur (`postgres` / `postgres`). Sur la prod, ces valeurs sont **remplacées** par les variables `SPRING_DATASOURCE_*` des fichiers ci-dessus : Spring Boot donne la priorité aux variables d'environnement. Le problème reste présent dans le code et fait partie des failles à corriger (partie Sec).
- L'application n'utilise pas le super-utilisateur `postgres`, mais un compte qui n'a accès qu'à sa propre base ;
- Le mot de passe n'est jamais affiché ni écrit dans ce dépôt ;
- PostgreSQL n'écoute que sur la machine elle-même (`127.0.0.1`), c'est le réglage par défaut de Debian : la base n'est pas joignable depuis Internet.

#### Tests
```
prod$ sudo ss -tlnp | grep 5432
LISTEN 0  244  127.0.0.1:5432  0.0.0.0:*  users:(("postgres",pid=3233,fd=6))
LISTEN 0  244      [::1]:5432     [::]:*  users:(("postgres",pid=3233,fd=5))

prod$ sudo sh -c 'grep URL /etc/truitteur/*.env'
/etc/truitteur/authentication.env:SPRING_DATASOURCE_URL=jdbc:postgresql://127.0.0.1:5432/db_authentication
/etc/truitteur/post.env:SPRING_DATASOURCE_URL=jdbc:postgresql://127.0.0.1:5432/db_post

prod$ sudo bash -c 'source /etc/truitteur/post.env; PGPASSWORD=$SPRING_DATASOURCE_PASSWORD psql -h 127.0.0.1 -U truitteur -d db_post -c "select current_user;"'
 current_user
--------------
 truitteur
```

Sources : [19], [20].

### Étape 4 – nginx et HTTPS (serveur de production)

**Ce que demande le sujet :** un nginx configuré en reverse proxy pour exposer l'application.

#### Le reverse proxy
nginx est le seul programme joignable depuis Internet (ports 80 et 443). Il a deux rôles :
- il **sert le site Angular** (des fichiers HTML/JS déposés dans `/var/www/truitteur`) ;
- il **transmet les appels à l'API** (`/authentication/…` et `/post/…`) à la gateway, qui n'écoute qu'en local (`127.0.0.1:8080`).

Les microservices et PostgreSQL ne sont donc jamais exposés directement.
```
Internet ──► NSG Azure ──► iptables ──► nginx (80/443) ─┬─► site Angular (/var/www/truitteur)
                                                        └─► gateway (127.0.0.1:8080) ──► authentication / post ──► PostgreSQL (127.0.0.1:5432)
                                                                 └── annuaire registry (127.0.0.1:8761) ──┘
```

#### HTTPS
Sans HTTPS, les mots de passe et les sessions des utilisateurs circuleraient en clair. Un certificat est délivré pour un **nom** : nous avons utilisé le nom DNS gratuit d'Azure, **`truitteur.francecentral.cloudapp.azure.com`** (*VM → Vue d'ensemble → Nom DNS*), sur une IP publique **statique**.

![Nom DNS Azure et IP statique](captures/27-azure-nom-dns-ip-statique.png)

Le port 443 a été ouvert dans le NSG Azure (règle `Allow-HTTPS`) :

![NSG avec la règle Allow-HTTPS](captures/29-nsg-allow-https.png)

Le certificat vient de **Let's Encrypt** (gratuit), obtenu avec certbot :
```bash
sudo apt install -y nginx certbot python3-certbot-nginx
sudo certbot certonly --nginx -d truitteur.francecentral.cloudapp.azure.com
```
Let's Encrypt vérifie que nous contrôlons bien le nom en appelant le serveur sur le port 80. Le certificat est valable 90 jours et **renouvelé automatiquement** par certbot.

#### Configuration
`/etc/nginx/sites-available/truitteur`
```nginx
# HTTP : redirection vers HTTPS
server {
    listen 80;
    server_name truitteur.francecentral.cloudapp.azure.com;
    return 301 https://$host$request_uri;
}

# HTTPS : site Angular + API vers la gateway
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
| Élément | Rôle |
|---------|------|
| Bloc `listen 80` | Toute visite en HTTP est redirigée vers HTTPS (code 301) |
| `ssl_certificate`, `ssl_certificate_key` | Le certificat et sa clé privée (la clé reste sur la VM) |
| `options-ssl-nginx.conf` | Réglages TLS recommandés, fournis par certbot (versions et algorithmes sûrs) |
| `Strict-Transport-Security` (HSTS) | Pendant 1 an, le navigateur n'utilisera plus que HTTPS pour ce site |
| `root`, `try_files` | Sert les fichiers du site Angular ; une adresse inconnue renvoie `index.html` (c'est Angular qui gère ses pages) |
| `location /authentication/`, `/post/` | Seuls ces deux chemins sont transmis à la gateway (`proxy_pass`) |
| `include proxy_params` | Fichier fourni par Debian : transmet à l'application le nom du site et l'adresse IP réelle du visiteur |

Nous avons aussi activé `server_tokens off;` dans `/etc/nginx/nginx.conf` (la ligne existait déjà, en commentaire) : nginx n'affiche plus son numéro de version, ce qui n'aide pas un attaquant à chercher des failles connues.
```bash
sudo sed -i 's/# server_tokens off;/server_tokens off;/' /etc/nginx/nginx.conf
sudo ln -s /etc/nginx/sites-available/truitteur /etc/nginx/sites-enabled/truitteur
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo systemctl reload nginx
```

#### Tests
```
poste$ curl -sI http://truitteur.francecentral.cloudapp.azure.com | head -2
HTTP/1.1 301 Moved Permanently
Server: nginx

poste$ curl -sI https://truitteur.francecentral.cloudapp.azure.com | grep -iE 'HTTP/|server|strict'
HTTP/1.1 502 Bad Gateway
Server: nginx
Strict-Transport-Security: max-age=31536000

prod$ sudo certbot renew --dry-run 2>&1 | grep -i congratulations
Congratulations, all simulated renewals succeeded:
```
Le **502** était normal à ce moment-là : nginx fonctionnait, mais l'application n'était pas encore déployée (voir la pipeline, étape 8).

Note obtenue sur SSL Labs (Qualys) :

![Note A+ sur SSL Labs](captures/30-ssllabs-a-plus.png)

Fichier : [`prod/nginx/truitteur`](prod/nginx/truitteur).

Sources : [21], [22], [23].

### Étape 5 – Service systemd (serveur de production)

**Ce que demande le sujet (bonus) :** une configuration systemd pour lancer l'application automatiquement au démarrage.

Un seul fichier sert aux quatre microservices : c'est un **modèle** (le `@` dans le nom). Dans `truitteur@post`, systemd remplace `%i` par `post`.

`/etc/systemd/system/truitteur@.service`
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
| Ligne | Rôle |
|-------|------|
| `After=postgresql.service` | Les services démarrent après la base de données |
| `User=truitteur` | Les services ne tournent pas en root, mais avec un compte sans droits ni connexion possible |
| `EnvironmentFile=-/etc/truitteur/%i.env` | Charge les identifiants de la base (étape 3). Le `-` veut dire « s'il existe » : `registry` et `gateway` n'ont pas de base |
| `SERVER_ADDRESS=127.0.0.1` | Chaque service n'écoute qu'en local : seul nginx (et les autres services) peuvent le joindre |
| `EUREKA_INSTANCE_IPADDRESS=127.0.0.1` | Les services s'inscrivent dans l'annuaire avec l'adresse locale, sur laquelle ils écoutent |
| `-Xmx384m` | Limite la mémoire de chaque service : les 4 tiennent dans les 8 Go de la VM avec PostgreSQL |
| `Restart=on-failure` | Si un service plante, systemd le relance après 10 secondes (par exemple si l'annuaire n'est pas encore prêt) |
| `StateDirectory=truitteur` | systemd crée `/var/lib/truitteur`, le seul dossier où l'application peut écrire |
| `NoNewPrivileges=true` | L'application ne peut jamais obtenir plus de droits (par exemple via `sudo`) |
| `PrivateTmp=true` | Elle a son propre `/tmp`, séparé du reste du système |
| `ProtectSystem=strict` | Tout le système de fichiers est en lecture seule pour elle |
| `ProtectHome=true` | Elle ne voit pas les dossiers personnels (`/home`) |

```bash
sudo systemctl daemon-reload
sudo systemctl enable truitteur@registry truitteur@gateway truitteur@authentication truitteur@post
```
Les services démarrent dès que la pipeline a livré les fichiers `.jar`. Une fois déployés :
```
prod$ systemctl is-active truitteur@registry truitteur@gateway truitteur@authentication truitteur@post
active
active
active
active

prod$ sudo ss -tlnp | grep java
LISTEN 0  100   [::ffff:127.0.0.1]:8761  *:*  users:(("java",pid=1516,fd=9))
LISTEN 0  100   [::ffff:127.0.0.1]:8189  *:*  users:(("java",pid=1553,fd=20))
LISTEN 0  100   [::ffff:127.0.0.1]:8085  *:*  users:(("java",pid=1541,fd=20))
LISTEN 0  4096  [::ffff:127.0.0.1]:8080  *:*  users:(("java",pid=1529,fd=21))

prod$ curl -s http://127.0.0.1:8761/eureka/apps | grep '<name>' | grep -v MyOwn
    <name>GATEWAY</name>
    <name>AUTHENTICATION</name>
    <name>POST</name>
```
Les 4 services écoutent uniquement en local, et les 3 services clients sont bien inscrits dans l'annuaire.

Fichier : [`prod/systemd/truitteur@.service`](prod/systemd/truitteur@.service).

Source : [24].

### Étape 6 – Compte de déploiement (serveur de production)

Jenkins, sur la VM CI/CD, doit pouvoir livrer la nouvelle version de l'application sur la prod. Nous avons créé pour cela un compte **`deploy`**, qui ne peut faire que deux choses : déposer les fichiers de l'application (les `.jar` et le site Angular) et redémarrer les services.

```bash
# Compte sans mot de passe
sudo adduser --disabled-password --gecos "" deploy

# deploy peut écrire les jar, l'application peut seulement les lire
sudo chown deploy:truitteur /opt/truitteur
sudo chmod 750 /opt/truitteur

# deploy dépose le site Angular, nginx le lit
sudo mkdir /var/www/truitteur
sudo chown deploy:deploy /var/www/truitteur
```

**Accès SSH** : seule la clé de Jenkins est acceptée, et seulement depuis l'adresse IP de la VM CI/CD.

`/home/deploy/.ssh/authorized_keys`
```
from="51.103.122.112",restrict ssh-ed25519 AAAA... jenkins-truitteur
```
- `from="51.103.122.112"` : même si elle était volée, la clé ne fonctionnerait pas depuis une autre machine ;
- `restrict` : pas de redirection de ports, pas de terminal interactif.

**Droits root** : seulement le redémarrage des 4 services.

`/etc/sudoers.d/deploy`
```
deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart truitteur@registry, /usr/bin/systemctl restart truitteur@gateway, /usr/bin/systemctl restart truitteur@authentication, /usr/bin/systemctl restart truitteur@post
```
```bash
sudo chmod 440 /etc/sudoers.d/deploy
sudo visudo -cf /etc/sudoers.d/deploy
```
`visudo -cf` vérifie la syntaxe : une erreur dans un fichier sudoers peut bloquer `sudo` pour tout le monde.

Enfin, `deploy` a été ajouté à `AllowUsers` dans la configuration SSH (étape 1).

#### Tests
```
prod$ sudo -u deploy sudo -n -l | tail -3
User deploy may run the following commands on truitteur-prod:
    (root) NOPASSWD: /usr/bin/systemctl restart truitteur@registry, /usr/bin/systemctl restart truitteur@gateway,
        /usr/bin/systemctl restart truitteur@authentication, /usr/bin/systemctl restart truitteur@post

prod$ ls -ld /opt/truitteur /var/www/truitteur
drwxr-x--- 2 deploy truitteur 4096 26 nov.  12:42 /opt/truitteur
drwxr-xr-x 2 deploy deploy    4096 23 déc.  19:44 /var/www/truitteur
```
Pour que Jenkins soit sûr de parler au bon serveur, nous lui avons transmis l'empreinte de la clé SSH de la prod :
```
prod$ ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
256 SHA256:GenGM375JJZ13LINT8veUnQ3VDjWJWo5yF/A9k5agzQ root@truitteur-prod (ED25519)
```

Organisation des droits sur la prod :

| Compte | Peut se connecter en SSH | Droits |
|--------|--------------------------|--------|
| `lucien` | Oui, par clé | Administrateur (`sudo`) |
| `deploy` | Oui, clé de Jenkins, depuis la CI/CD uniquement | Écrire dans `/opt/truitteur` et `/var/www/truitteur`, redémarrer les 4 services |
| `truitteur` | Non | Lire les jar, écrire dans `/var/lib/truitteur` |

Avec ce découpage, l'application ne peut pas modifier son propre code : même si un service était piraté, l'attaquant ne pourrait pas remplacer les fichiers `.jar` ni le site.

Fichiers : [`prod/deploy/authorized_keys`](prod/deploy/authorized_keys), [`prod/deploy/sudoers-deploy`](prod/deploy/sudoers-deploy), [`prod/setup-prod.sh`](prod/setup-prod.sh).

Sources : [25], [26].

### Bonus – Ajouts de sécurité (serveur de production)

Une fois le minimum demandé terminé, nous avons ajouté quelques protections supplémentaires.

#### fail2ban : bloquer les attaques par force brute sur SSH
Sur Internet, des robots essaient en permanence de se connecter en SSH à toutes les adresses. fail2ban surveille les connexions ratées et **bannit pendant 1 heure** une adresse IP qui échoue 5 fois.

```bash
sudo apt install -y fail2ban python3-systemd
sudo nano /etc/fail2ban/jail.local
```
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
| Ligne | Rôle |
|-------|------|
| `[sshd]` / `enabled = true` | Active la surveillance du service SSH |
| `backend = systemd` | Sur Debian 12, les connexions sont enregistrées dans le journal de systemd (et non plus dans `/var/log/auth.log`) |
| `maxretry = 5` | Nombre d'échecs avant bannissement |
| `bantime = 1h` | Durée du bannissement |

```
prod$ sudo fail2ban-client status sshd
Status for the jail: sshd
|- Filter
|  |- Currently failed: 0
|  |- Total failed:     0
|  `- Journal matches:  _SYSTEMD_UNIT=sshd.service + _COMM=sshd
`- Actions
   |- Currently banned: 0
   |- Total banned:     0
   `- Banned IP list:
```

Fichier : [`prod/fail2ban/jail.local`](prod/fail2ban/jail.local).

Sources : [17], [18].

#### Journaliser les paquets bloqués (iptables)
Pour savoir ce que le pare-feu refuse, nous avons ajouté une ligne juste avant `COMMIT` dans `/etc/iptables/rules.v4` :
```
-A INPUT -m limit --limit 5/min -j LOG --log-prefix "IPT-DROP: "
```
Placée après toutes les règles `ACCEPT`, elle ne voit passer que les paquets qui vont être bloqués par la politique `DROP`. Elle les écrit dans le journal du noyau, avec au maximum 5 lignes par minute pour ne pas remplir le disque.
```bash
sudo nano /etc/iptables/rules.v4
sudo iptables-apply -t 120 /etc/iptables/rules.v4
```
```
prod$ sudo iptables -S INPUT | tail -1
-A INPUT -m limit --limit 5/min -j LOG --log-prefix "IPT-DROP: "

prod$ sudo journalctl -k | grep "IPT-DROP:"
(aucune ligne)
```
Le journal reste vide, et c'est normal : le NSG Azure, placé avant la VM, ne laisse passer que les ports 22, 80 et 443, qu'iptables accepte. Les paquets envoyés vers d'autres ports sont arrêtés par le NSG et n'atteignent jamais iptables. Les deux pare-feu se complètent : iptables ne verrait des paquets refusés que si le NSG était mal configuré.


### Étape 1 et 2 (CI/CD) – SSH, fail2ban et pare-feu de `truitteur-cicd`

**Statut : SSH, fail2ban, mises à jour automatiques et iptables appliqués et testés sur `truitteur-cicd`.**

#### Objectif
Appliquer sur la VM CI/CD la même sécurité que sur la prod : SSH par clé uniquement, sans root, et un pare-feu iptables « tout en DROP ». Je me suis appuyé sur le kit de Lucien (`cicd/`), mais j'ai tapé les commandes à la main plutôt que de lancer le script, pour comprendre ce que fait chaque réglage.

#### Point de départ
Avant de durcir, `sshd -T` montrait une configuration par défaut : root autorisé par clé (`without-password`), `authenticationmethods any` et aucune liste blanche d'utilisateurs.

![sshd -T avant le durcissement](captures/14-ssh-cicd-avant-durcissement.png)

#### Une différence avec la prod : le compte `azureuser`
Ma VM a été créée avec le compte par défaut `azureuser` (et non `ayoub`, comme le prévoyait le kit). Le kit contenait `AllowUsers ayoub` : appliqué tel quel, il m'aurait **bloqué dehors**, car `sshd -t` vérifie la syntaxe mais pas l'existence de l'utilisateur. J'ai donc mis `AllowUsers azureuser` et j'ai corrigé le fichier du dépôt.

#### SSH
Fichier : [`cicd/ssh/00-hardening.conf`](cicd/ssh/00-hardening.conf) → `/etc/ssh/sshd_config.d/00-hardening.conf`. Les réglages de base sont les mêmes que pour la prod (voir l'étape 1 plus haut). Après `sudo sshd -t && sudo systemctl reload ssh`, j'ai gardé une session ouverte et testé depuis un deuxième terminal.

![Fichier de configuration et rechargement](captures/15-ssh-cicd-fichier-hardening.png)

| Test (depuis mon poste) | Résultat attendu | Résultat |
|-------------------------|------------------|----------|
| `ssh -i ... root@<IP>` | Refus | ✅ `Permission denied (publickey)` |
| `ssh -o PubkeyAuthentication=no azureuser@<IP>` | Refus | ✅ `Permission denied (publickey)` |
| `ssh -i ... azureuser@<IP>` (clé + passphrase) | Connexion | ✅ Connexion |

![Connexion par clé](captures/16-ssh-cicd-connexion-ok.png)
![Root et mot de passe refusés](captures/17-ssh-cicd-root-et-mot-de-passe-refuses.png)

Configuration effective après durcissement (`permitrootlogin no`, `passwordauthentication no`, `allowusers azureuser`, `authenticationmethods publickey`) :

![sshd -T après le durcissement](captures/18-ssh-cicd-config-effective.png)

#### fail2ban et mises à jour automatiques
- **fail2ban** (jail `sshd`, `backend = systemd`) : bannit 1 h une IP après 5 échecs en 10 min. `fail2ban-client status sshd` montre la jail active, avec le filtre `_SYSTEMD_UNIT=sshd.service + _COMM=sshd`.

![Statut de la jail sshd de fail2ban](captures/25-fail2ban-cicd-statut.png)
- **unattended-upgrades** : correctifs de sécurité installés automatiquement chaque jour (`20auto-upgrades`). Le test `--dry-run` s'exécute sans erreur.

![Test des mises à jour automatiques](captures/19-cicd-mises-a-jour-auto.png)

#### Pare-feu iptables
Fichiers : [`cicd/iptables/rules.v4`](cicd/iptables/rules.v4) et [`cicd/iptables/rules.v6`](cicd/iptables/rules.v6) → `/etc/iptables/`. Les règles reprennent le principe de celles de la prod (tout en `DROP` en entrée et en sortie, services internes Azure autorisés), avec en plus la journalisation des paquets refusés et trois différences :

| Différence | Pourquoi |
|------------|----------|
| Entrée **80 et 443** ouverts | Le futur nginx exposera Jenkins, SonarQube et Nexus. Leurs ports internes (8080, 9000, 8081) ne seront **pas** ouverts : nginx les joindra par la boucle locale |
| Sortie **TCP 22 vers l'IP de la prod uniquement** | La CI/CD doit livrer l'application sur la prod ; tout autre SSH sortant reste bloqué |
| Sortie 80/443 conservée | `apt`, Maven Central, GitHub (clones en HTTPS), plugins Jenkins et Sonar |

Le fichier du dépôt contient `__PROD_IP__` à la place de l'IP de la prod : `setup-cicd.sh` le remplace (`sudo PROD_IP=<IP> bash setup-cicd.sh`). Sur la VM, j'ai écrit l'IP directement.

**Pare-feu à états :** les règles `conntrack` n'ouvrent que le début des conversations (`NEW`) vers les ports voulus, laissent passer leurs réponses (`ESTABLISHED,RELATED`) et rejettent les paquets incohérents (`INVALID`). IPv6 n'étant pas utilisé, `rules.v6` bloque tout sauf la boucle locale, pour qu'il ne serve pas de contournement.

**Méthode :** vérification de la syntaxe (`iptables-restore --test`), puis `iptables-apply -t 120` : les règles sont annulées automatiquement si on ne confirme pas, depuis une **nouvelle** connexion SSH, que l'accès fonctionne. Les règles sont rechargées au démarrage par `netfilter-persistent`.

![Règles et application avec iptables-apply](captures/20-iptables-cicd-regles-et-application.png)

| Test | Résultat attendu | Résultat |
|------|------------------|----------|
| `iptables -S` | Politiques `DROP` | ✅ `INPUT`, `FORWARD` et `OUTPUT` en `DROP` |
| `sudo apt update` | Fonctionne (DNS Azure + HTTPS sortant) | ✅ `All packages are up to date.` |
| Connexion sortante vers `1.1.1.1:22` | Bloquée | ✅ `SORTIE 22 BLOQUEE` |

![Politiques DROP](captures/23-iptables-cicd-politiques-drop.png)
![apt update avec le pare-feu actif](captures/21-iptables-cicd-apt-update.png)
![SSH sortant vers une autre IP bloqué](captures/22-iptables-cicd-sortie-ssh-bloquee.png)
![Règles toujours actives après le redémarrage](captures/24-iptables-cicd-apres-redemarrage.png)

#### Problèmes rencontrés
- `E: Unable to locate package fail2ban` : j'avais oublié `apt update`, la liste des paquets était vide.
- Deux commandes collées sur la même ligne (`...fail2bansudo systemctl...`) : le terminal avait fusionné la fin d'une ligne avec le début de la suivante. Il faut coller les commandes une par une.
- Le kit prévoyait `AllowUsers ayoub` alors que mon compte est `azureuser` (voir plus haut).

#### À compléter plus tard
- Lucien doit autoriser l'IP de la CI/CD dans le NSG de la prod et ajouter un compte de déploiement dans son `AllowUsers`.
- La VM est en Spot et désallouée entre les séances : si son IP publique change, ou celle de la prod, il faut mettre à jour la règle de sortie vers la prod.
- ~~Installer ensuite Java 17, Maven, git, puis Jenkins et nginx~~ : fait aux étapes 3 et 4 (CI/CD) ci-dessous ; restent SonarQube et Nexus.

### Étapes 3 et 4 (CI/CD) – Java, Jenkins, nginx et HTTPS sur `truitteur-cicd`

**Où j'en suis : Jenkins 2.580.3 est installé, accessible en HTTPS derrière nginx, et mon compte administrateur est créé. Il reste SonarQube et Nexus à installer.**

#### Ce que je voulais faire
Sur la VM CI/CD, je devais installer ce qu'il faut pour compiler Truitteur (JDK 17, Maven, git), puis Jenkins. Je voulais aussi qu'on puisse l'ouvrir dans un navigateur **sans exposer son port directement**. Jenkins n'écoute qu'en local, et c'est nginx (en HTTPS) qui reçoit les visiteurs.

```
Navigateur ──► NSG Azure ──► iptables ──► nginx :443 (HTTPS) ──► Jenkins 127.0.0.1:8080
```

#### Java 17, Maven et git
```bash
sudo apt update
sudo apt install -y openjdk-17-jdk-headless maven git
```
J'ai obtenu OpenJDK **17.0.21.1** (`java` et `javac`), Maven **3.8.7** et git **2.39.5**.

Ici j'installe un **JDK** (qui contient le compilateur `javac`), alors que la prod n'a qu'un **JRE**. C'est logique : on fabrique le `.jar` sur la CI/CD, puis on le fait tourner sur la prod. Maven télécharge les dépendances du `pom.xml`, compile, lance les tests et crée le `.jar` avec `mvn package`.

*(Ma première installation a échoué avec `404 Not Found` sur `libcups2`. Le miroir Debian avait remplacé ce paquet par une version plus récente. Un `apt update` a réglé le problème.)*

#### Pourquoi un deuxième Java (21) ?
Jenkins est lui-même écrit en Java, et sa doc dit qu'il faut **Java 21 ou plus** [3]. Au premier démarrage avec Java 17, il a refusé de se lancer (voir « Les problèmes que j'ai eus »).

Le sujet impose Java 17 pour **compiler Truitteur**, donc ça ne change pas. J'ai laissé les deux versions cohabiter :

| Java | À quoi il sert | Où |
|------|----------------|----|
| 17 (OpenJDK, Debian) | Compiler et tester Truitteur avec Maven | Java **par défaut** du système |
| 21 (Temurin) | Faire tourner Jenkins | Seulement pour le service Jenkins |

Debian 12 n'a pas Java 21 dans ses dépôts. J'ai donc ajouté le dépôt officiel d'Adoptium (Temurin) [4] et installé seulement le **JRE** (`temurin-21-jre`, 21.0.13.1), parce que Jenkins n'a pas besoin du compilateur.

Cette installation a fait passer `java` en 21 par défaut. Je l'ai remis en 17 avec `sudo update-alternatives --config java` (mode manuel).

![update-alternatives : Java 17 remis par défaut](captures/32-java-update-alternatives.png)
![java -version : 17.0.21.1](captures/33-java-version-17.png)
![Paquet temurin-21-jre disponible via le dépôt Adoptium](captures/34-temurin21-depot-adoptium.png)

#### Les dépôts externes : une clé pour chaque dépôt
Adoptium et Jenkins ne sont pas dans les dépôts Debian. Ajouter un dépôt externe, c'est faire confiance à son éditeur, puisque ses paquets s'installent en root. J'ai donc donné à chaque dépôt **sa propre clé** (`signed-by=`), rangée dans `/etc/apt/keyrings/`.

Je n'ai pas mis les clés dans `trusted.gpg.d`, parce qu'une clé placée là serait acceptée pour tous les dépôts.

```bash
# Adoptium (Java 21)
wget -qO - https://packages.adoptium.net/artifactory/api/gpg/key/public | gpg --dearmor | sudo tee /etc/apt/keyrings/adoptium.gpg > /dev/null
echo "deb [signed-by=/etc/apt/keyrings/adoptium.gpg] https://packages.adoptium.net/artifactory/deb bookworm main" | sudo tee /etc/apt/sources.list.d/adoptium.list

# Jenkins (version LTS)
sudo wget -O /etc/apt/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" | sudo tee /etc/apt/sources.list.d/jenkins.list > /dev/null
```

![Clé du dépôt Jenkins téléchargée](captures/35-jenkins-cle-depot.png)
![Dépôt Jenkins ajouté, apt update lit Adoptium et Jenkins sans erreur de signature](captures/36-jenkins-depot-source.png)
![Jenkins 2.580.3 disponible](captures/37-jenkins-apt-policy.png)

#### Installation de Jenkins (et mon premier échec)
```bash
sudo apt install -y jenkins
```
L'installation se termine, mais le service ne démarre pas (`Could not execute systemctl`, puis `failed`). J'ai regardé le journal et la cause était claire : *« Running with Java 17 ... which is older than the minimum required version (Java 21). Supported Java versions are: [21, 25] »*.

![Installation de Jenkins](captures/38-jenkins-installation.png)
![Échec au démarrage : Java 17 trop ancien](captures/39-jenkins-echec-java17.png)

**Comment j'ai corrigé : une surcharge systemd.** Je n'ai pas modifié le fichier du paquet, car il serait écrasé à la prochaine mise à jour. J'ai créé un fichier dans `/etc/systemd/system/jenkins.service.d/` qui dit à Jenkins quel Java utiliser, lui seul (`JAVA_HOME`). Ensuite j'ai rechargé systemd et levé le blocage « trop d'échecs » :
```bash
sudo systemctl daemon-reload
sudo systemctl reset-failed jenkins
sudo systemctl start jenkins
```
Maintenant Jenkins tourne avec `/usr/lib/jvm/temurin-21-jre-amd64/bin/java`, et le reste du système reste en Java 17.

![Surcharge systemd et démarrage réussi avec Java 21](captures/40-jenkins-override-et-demarrage.png)
![Jenkins répond en local sur le port 8080](captures/41-jenkins-reponse-locale.png)

#### Un nom de domaine pour la CI/CD
Comme pour la prod, un certificat HTTPS s'obtient pour un **nom**, pas pour une IP. J'ai utilisé l'étiquette DNS gratuite d'Azure sur l'IP publique de la VM, en attribution **statique** pour que l'IP ne change pas : `truitteur-cicd.francecentral.cloudapp.azure.com`. Le nom est bien résolu (`nslookup`). L'IP est masquée sur les captures.

![Étiquette DNS et IP statique (IP masquée)](captures/31-azure-cicd-nom-dns-ip-statique.png)

#### nginx : un reverse proxy devant Jenkins
Un reverse proxy, c'est un serveur placé devant l'application. Les visiteurs parlent à nginx, et c'est lui qui transmet à Jenkins.

```bash
sudo apt install -y nginx
echo 'server_tokens off;' | sudo tee /etc/nginx/conf.d/00-securite.conf   # cache la version de nginx
```
La config du site est dans [`cicd/nginx/jenkins`](cicd/nginx/jenkins) (copiée dans `/etc/nginx/sites-available/jenkins`). Elle envoie tout vers `127.0.0.1:8080`. Elle transmet aussi à Jenkins l'adresse du visiteur et le protocole d'origine (`X-Forwarded-*`), dont il a besoin pour fabriquer ses liens.

On active le site avec un lien dans `sites-enabled/`, et on retire la page par défaut :
```bash
sudo ln -s /etc/nginx/sites-available/jenkins /etc/nginx/sites-enabled/jenkins
sudo rm /etc/nginx/sites-enabled/default      # supprime le lien, pas le fichier
sudo nginx -t && sudo systemctl reload nginx  # je teste avant de recharger
```

![nginx installé et actif](captures/43-nginx-installation.png)
![Page d'accueil nginx, vue depuis Internet](captures/44-nginx-page-accueil.png)
![server_tokens off, test et rechargement](captures/45-nginx-server-tokens.png)
![Création du site Jenkins](captures/46-nginx-site-jenkins-creation.png)
![Activation du site](captures/47-nginx-activation-site.png)
![nginx transmet à Jenkins : 403 attendu (Jenkins pas encore débloqué)](captures/48-nginx-rechargement-403.png)

Au début, le `403 Forbidden` m'a surpris. En fait il est **normal** : il prouve que la requête a traversé nginx et atteint Jenkins, qui refuse tout tant que l'administrateur n'est pas créé. Si Jenkins avait été injoignable, j'aurais eu un `502`.

#### Pare-feu Azure (NSG) : deux règles
| Règle | Port | Source | Pourquoi |
|-------|------|--------|----------|
| `Allow-HTTP` (priorité 1010) | 80 | Tout Internet | Let's Encrypt vérifie le nom en se connectant au port 80. Ses serveurs n'ont pas d'IP fixe, et le renouvellement automatique (tous les 60 jours environ) en a aussi besoin. Ce port ne sert qu'à rediriger vers HTTPS ou à répondre `404`. |
| `Allow-HTTPS-admin` (priorité 1020) | 443 | **Mon IP uniquement** | Jenkins est un outil d'administration qui peut exécuter du code sur le serveur, donc il ne doit pas être visible de tout Internet. J'ajouterai les IP de l'équipe quand il le faudra. |

Côté VM, iptables autorisait déjà les ports 80 et 443 depuis l'étape 2 (`-p tcp -m multiport --dports 80,443`).

![Règle Allow-HTTP](captures/42-nsg-regle-http.png)
![Règle Allow-HTTPS-admin (IP masquée)](captures/50-nsg-regle-https.png)

#### Certificat HTTPS (Let's Encrypt)
```bash
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d truitteur-cicd.francecentral.cloudapp.azure.com --redirect --agree-tos --no-eff-email
```
certbot a modifié nginx tout seul : écoute sur le 443 avec le certificat, et redirection HTTP → HTTPS (`301`). Les autres noms reçoivent une `404`.

Le certificat expire le 06/03/2027, et un minuteur systemd (`certbot.timer`) le renouvelle automatiquement.

J'ai enregistré le compte Let's Encrypt **sans e-mail**. J'ai appris que Let's Encrypt n'envoie plus d'alertes d'expiration [5]. Il faut donc surveiller le renouvellement nous-mêmes, avec `certbot renew --dry-run` et `systemctl list-timers`.

![Minuteur certbot et renouvellement simulé réussi](captures/49-certbot-renouvellement.png)

#### Assistant de démarrage de Jenkins
Le mot de passe de déblocage se lit sur la VM (`/var/lib/jenkins/secrets/initialAdminPassword`). Il ne sert qu'une fois et ne doit jamais être publié. Ensuite j'ai :
- installé les **plugins suggérés** (Pipeline, git, etc.) ;
- créé mon compte administrateur personnel, avec un mot de passe unique ;
- vérifié que l'URL de Jenkins commence bien par `https://`.

![Page « Débloquer Jenkins » en HTTPS](captures/51-jenkins-debloquer.png)
![Choix des plugins](captures/52-jenkins-plugins.png)
![URL de Jenkins en https](captures/53-jenkins-url.png)
![Tableau de bord de Jenkins](captures/54-jenkins-tableau-de-bord.png)

#### Jenkins n'écoute plus qu'en local
Au début, Jenkins écoutait sur toutes les interfaces (`*:8080`). Le NSG et iptables bloquaient déjà ce port, mais j'ai voulu ajouter une protection de plus (défense en profondeur). J'ai mis `JENKINS_LISTEN_ADDRESS=127.0.0.1` dans la surcharge systemd. Maintenant seul nginx, sur la même VM, peut joindre Jenkins.

![Avant : *:8080](captures/55-jenkins-ecoute-avant.png)
![Surcharge systemd finale](captures/56-jenkins-override-listen.png)
![Après : 127.0.0.1:8080 uniquement](captures/57-jenkins-ecoute-apres.png)

#### Fichiers du dépôt
- [`cicd/jenkins/override.conf`](cicd/jenkins/override.conf) → `/etc/systemd/system/jenkins.service.d/override.conf` (Java 21 et écoute locale)
- [`cicd/nginx/jenkins`](cicd/nginx/jenkins) → `/etc/nginx/sites-available/jenkins` (version finale, après certbot)
- [`cicd/nginx/00-securite.conf`](cicd/nginx/00-securite.conf) → `/etc/nginx/conf.d/00-securite.conf`
- Le certificat et sa clé privée restent sur la VM (`/etc/letsencrypt/`) et ne sont **pas** mis sur GitHub.

![Configuration nginx finale](captures/58-nginx-config-finale.png)

#### Mes tests
| Test | Ce que j'attends | Résultat |
|------|------------------|----------|
| `java -version` après Java 21 | 17 (Java par défaut inchangé) | ✅ `17.0.21.1` (après `update-alternatives`) |
| `systemctl status jenkins` | Actif, avec Java 21 | ✅ `active (running)`, `temurin-21-jre-amd64` |
| `curl -sI http://localhost:8080/login` | Jenkins répond en local | ✅ `200 OK` |
| `curl -sI http://localhost` | nginx répond, sans sa version | ✅ `Server: nginx` |
| `curl -sI http://localhost -H "Host: <nom>"` | Transmis à Jenkins, refusé avant le déblocage | ✅ `403 Forbidden` |
| `sudo certbot renew --dry-run` | Renouvellement simulé réussi | ✅ `all simulated renewals succeeded` |
| `systemctl list-timers \| grep certbot` | Minuteur programmé | ✅ `certbot.timer` |
| `ss -tlnp \| grep 8080` | Jenkins seulement en local | ✅ `127.0.0.1:8080` (avant : `*:8080`) |
| Navigateur → `https://truitteur-cicd...` | Cadenas, page de déblocage puis tableau de bord | ✅ |

#### Les problèmes que j'ai eus
- **`404 Not Found` sur `libcups2`** pendant `apt install` : ma liste de paquets était périmée. `apt update` l'a réglé.
- **Jenkins ne démarre pas avec Java 17** : il exige Java 21 [3]. J'ai installé Temurin 21 à côté et ajouté une surcharge systemd (voir plus haut).
- **Le site ne répondait pas depuis Internet** (`Connection timed out` sur le port 80), alors que nginx répondait en local. J'ai comparé les compteurs d'iptables avant et après mon test (`iptables -L INPUT -n -v`) : ils n'avaient pas bougé, donc rien n'arrivait à la VM. Le problème venait du NSG, où je n'avais pas encore créé la règle `Allow-HTTP`. Une fois ajoutée, la page nginx s'est affichée. Ce que j'en retiens : iptables et le NSG doivent **tous les deux** laisser passer.
- **Certificat à refaire** : certbot avait modifié le fichier nginx de Jenkins. J'ai supprimé le certificat, remis le fichier d'origine et refait la demande pour avoir une installation propre.

#### Ce qu'il me reste à faire
- Ajouter les IP de Lucas, Lucien et Steven à la règle `Allow-HTTPS-admin` quand ils auront besoin de Jenkins (pour l'instant il n'y a que la mienne).
- Ajouter l'en-tête HSTS à nginx, comme sur la prod, puis tester avec SSL Labs.
- Lire l'avertissement de Jenkins dans « Administrer Jenkins » (la pastille rouge) et décider où tournent les builds (le nœud intégré a 2 exécuteurs).
- SonarQube (étape 5) et Nexus (étape 6) sont installés et reliés à Jenkins (étape 7) ; reste à écrire le `Jenkinsfile` dans `pipeline/`.
- Mettre toutes ces commandes dans un script de réinstallation de la CI/CD, comme `cicd/setup-cicd.sh` pour la sécurité de base.

### Étape 5 (CI/CD) – Durcissement de Jenkins et installation de SonarQube

#### Ce que je voulais faire
Reprendre la CI/CD après la pause : vérifier que tout redémarre bien, durcir un peu Jenkins, puis installer **SonarQube** (l'outil qui analyse le code pour y trouver des bugs et des failles) derrière le même nginx en HTTPS.

#### Vérifications et petites corrections
- Après le redémarrage de la VM, `systemctl is-active jenkins nginx fail2ban` répond trois fois `active`.
- Ma connexion SSH se figeait après quelques minutes sans rien taper : c'est le délai d'inactivité de l'IP publique Azure (4 minutes). J'ai ajouté `ServerAliveInterval 30` dans mon `~/.ssh/config` côté PC pour que le client envoie un signal régulier.
- Dans Jenkins (Administrer Jenkins → Security), « Allow anonymous read access » était coché : n'importe qui pouvait lire l'interface sans compte. Je l'ai décoché. Les autres avertissements (builds sur le nœud intégré, Java 21 en fin de support en septembre 2027, CSP) sont notés pour plus tard.

![Services actifs après le redémarrage](captures/59-jenkins-services-actifs-apres-redemarrage.png)
![Avertissements de Jenkins](captures/60-jenkins-avertissements.png)
![Accès anonyme : avant](captures/61-jenkins-acces-anonyme-avant.png)
![Accès anonyme : après](captures/62-jenkins-acces-anonyme-apres.png)

#### Pourquoi SonarQube ?
Dans une chaîne DevSecOps, SonarQube sert de « porte de qualité » : à chaque build, il analyse le code et signale les bugs, les mauvaises pratiques et les vulnérabilités. Le pipeline pourra ensuite refuser un code qui ne passe pas la porte.

#### Préparation de la VM
- **Ressources** : 15 Gio de RAM, 2 processeurs, 58 Go libres. C'est suffisant (SonarQube embarque Elasticsearch, qui consomme beaucoup).
- **Java** : je garde Java 17 par défaut pour compiler Truitteur. SonarQube demande Java 21 [6].
- **PostgreSQL 15** [6] : j'ai créé un utilisateur `sonarqube` et une base du même nom (UTF8), puis j'ai donné à l'utilisateur un mot de passe aléatoire de 24 caractères, généré avec `openssl` et gardé dans un fichier en `umask 077`. Le mot de passe n'est jamais affiché ni publié.
- **Réglages du noyau** : `vm.max_map_count=524288` et `fs.file-max=131072`, mis dans `/etc/sysctl.d/99-sonarqube.conf`. Le premier est la limite de zones mémoire par processus et le second le nombre maximal de fichiers ouverts ; Elasticsearch refuse de démarrer si ces valeurs sont trop basses. Les valeurs s'appliquent même après un redémarrage grâce au fichier.
- **Utilisateur dédié** : `sonarqube`, compte système sans dossier personnel et avec le shell `nologin`. Personne ne peut s'y connecter, et si SonarQube est compromis, l'attaquant n'a que les droits de ce compte.

![Ressources de la VM](captures/64-sonar-ressources-vm.png)
![PostgreSQL 15](captures/65-sonar-postgresql-version.png)
![Création de l'utilisateur et de la base](captures/66-sonar-base-et-utilisateur.png)
![Mot de passe de la base (non affiché)](captures/67-sonar-mot-de-passe-base.png)
![Réglages du noyau](captures/68-sonar-noyau-sysctl.png)
![Vérification des réglages](captures/69-sonar-noyau-verification.png)
![Utilisateur système sonarqube](captures/70-sonar-utilisateur-systeme.png)

#### Téléchargement et installation
J'ai installé SonarQube Community Build 26.12 avec l'archive ZIP plutôt que Docker, pour ne pas mélanger Docker avec les règles iptables déjà en place (Docker ajoute ses propres règles). J'ai vérifié l'archive avec son empreinte **sha256** (réponse `OK`) avant de la décompresser dans `/opt/sonarqube`, puis donné ce dossier à l'utilisateur `sonarqube`.

![Installation de unzip](captures/71-sonar-installation-unzip.png)
![Lien de téléchargement valide](captures/72-sonar-lien-telechargement.png)
![Téléchargement et vérification sha256](captures/73-sonar-telechargement-empreinte.png)
![Décompression](captures/74-sonar-decompression.png)
![Droits sur /opt/sonarqube](captures/75-sonar-droits-opt.png)

#### Configuration
J'ai ajouté à `sonar.properties` la connexion à PostgreSQL et fait écouter SonarQube **uniquement en local** (`127.0.0.1:9000`), comme pour Jenkins. Le fichier est en `chmod 640` (lecture seule pour le groupe, rien pour les autres) car il contient le mot de passe de la base. J'ai vérifié le contenu avec `grep -v password` pour ne pas l'afficher.

![Ajout de la configuration](captures/76-sonar-configuration.png)
![Droits du fichier de configuration](captures/77-sonar-droits-fichier-config.png)

#### Service systemd et mon erreur sur Java
J'ai écrit [`sonarqube.service`](cicd/sonarqube/sonarqube.service), avec l'utilisateur `sonarqube` et des limites de fichiers ouverts et de processus.

![Vérification de Java 21](captures/78-sonar-java21-verification.png)
![Fichier du service](captures/79-sonar-service-fichier.png)
![daemon-reload et lecture du service](captures/80-sonar-service-daemon-reload.png)
![Démarrage du service](captures/81-sonar-demarrage-service.png)

**Premier échec.** Je pensais que le JRE 21 de Jenkins suffisait. Mais SonarQube s'arrête avec `Module jdk.jlink not found` : il lui faut le **JDK** 21 complet, et non le JRE, que j'avais déjà [6]. C'était mon erreur de ne pas avoir relu la documentation avant. J'ai installé `temurin-21-jdk` et changé `SONAR_JAVA_PATH` dans le service.

![Échec : module jdk.jlink introuvable](captures/82-sonar-echec-jdk-jlink.png)

**Effet de bord.** Installer le JDK 21 a fait passer `javac` en version 21, alors que je compile Truitteur en Java 17. J'ai remis `javac` en 17 avec `update-alternatives --set javac`. `java -version` reste en 17. Les autres outils du JDK 21 (`jar`, `jlink`, `keytool`…) restent en mode automatique sur Temurin 21 : sans conséquence pour le projet, mais à savoir.

![javac passé en 21](captures/83-jdk21-javac-passe-en-21.png)
![javac remis en 17](captures/84-jdk21-javac-remis-en-17.png)

Ensuite SonarQube a démarré : l'API locale répond `"status":"UP"` (il faut attendre un peu au premier lancement, elle répond d'abord `STARTING`).

![Statut UP](captures/85-sonar-statut-up.png)

#### SonarQube sous `/sonar` derrière nginx
Plutôt qu'un deuxième nom de domaine, j'ai mis SonarQube sous un chemin : `https://<nom de la VM>/sonar`. Pour cela :
1. `sonar.web.context=/sonar` dans `sonar.properties`, puis redémarrage du service.
2. Un fichier nginx séparé [`cicd/nginx/sonarqube.conf`](cicd/nginx/sonarqube.conf) (dans `/etc/nginx/snippets/`), inclus dans le serveur de Jenkins avec une ligne `include`. J'ai fait une sauvegarde du fichier avant, ajouté la ligne avec `sed`, vérifié avec `nginx -t` puis fait `reload`.

Le HTTPS et la restriction du port 443 à mon IP sont ceux de Jenkins : je n'ai rien à rouvrir dans le pare-feu.

![Chemin /sonar et redémarrage](captures/86-sonar-chemin-sonar-et-redemarrage.png)
![Fichier nginx de SonarQube](captures/87-nginx-snippet-sonarqube.png)
![Branchement dans nginx et nginx -t](captures/88-nginx-branchement-et-test.png)
![Tests HTTPS](captures/89-nginx-sonar-tests-https.png)

#### Premier accès
La page de connexion s'affiche en HTTPS avec le cadenas. J'ai changé tout de suite le mot de passe par défaut de `admin` (le compte par défaut est connu de tout le monde), avec un mot de passe fort, puis j'arrive sur la page de création de projet.

![Page de connexion](captures/90-sonar-page-connexion.png)
![Page d'accueil après changement du mot de passe](captures/91-sonar-page-accueil.png)

#### Fichiers du dépôt
- [`cicd/sonarqube/sonarqube.service`](cicd/sonarqube/sonarqube.service) → `/etc/systemd/system/sonarqube.service`
- [`cicd/sonarqube/99-sonarqube.conf`](cicd/sonarqube/99-sonarqube.conf) → `/etc/sysctl.d/99-sonarqube.conf`
- [`cicd/sonarqube/sonar.properties.ajouts`](cicd/sonarqube/sonar.properties.ajouts) → lignes ajoutées à `/opt/sonarqube/conf/sonar.properties` (**sans** le mot de passe)
- [`cicd/nginx/sonarqube.conf`](cicd/nginx/sonarqube.conf) → `/etc/nginx/snippets/sonarqube.conf`
- [`cicd/nginx/jenkins`](cicd/nginx/jenkins) mis à jour avec la ligne `include`.

#### Mes tests
| Test | Ce que j'attends | Résultat |
|------|------------------|----------|
| `sudo sysctl vm.max_map_count fs.file-max` | 524288 et 131072 | ✅ |
| `sha256sum -c` sur l'archive | `OK` | ✅ |
| `curl http://127.0.0.1:9000/sonar/api/system/status` | `"status":"UP"` | ✅ |
| `sudo nginx -t` | syntaxe OK | ✅ |
| `curl -sI https://<nom>/sonar/` (en local) | `200` | ✅ |
| `curl -sI https://<nom>/` | `403` (Jenkins protégé) | ✅ |
| Navigateur → `/sonar` | page de connexion en HTTPS | ✅ |

#### Les problèmes que j'ai eus
- **SSH qui se fige** : délai d'inactivité Azure, réglé par `ServerAliveInterval`.
- **`sysctl: command not found`** : `sysctl` est dans `/usr/sbin`, que l'utilisateur normal n'a pas dans son `PATH` ; avec `sudo` ça marche.
- **`systemctl cat` refusé** : mon fichier de service avait été créé avec des droits trop stricts. `chmod 644` l'a réglé.
- **SonarQube ne démarre pas** : JRE au lieu de JDK (voir plus haut).
- **SonarQube arrêté après la pause** : le service n'était pas activé au démarrage. `systemctl enable` l'a réglé.

#### Ce qu'il me reste à faire
- Relier Jenkins et SonarQube (jeton d'analyse et plugin), puis écrire le `Jenkinsfile` dans `pipeline/` en fixant `JAVA_HOME` sur Java 17 (les processus lancés par Jenkins héritent de Java 21).
- Faire tourner les builds sur un agent séparé plutôt que sur le nœud intégré.
- Restreindre la règle SSH du NSG, ajouter HSTS et les IP de l'équipe sur le port 443.
- Mettre ces commandes dans un script de réinstallation.

### Étape 6 (CI/CD) – Installation de Nexus Repository

#### Ce que je voulais faire
Installer **Nexus Repository 3** sur `truitteur-cicd`, derrière le même nginx et le même HTTPS que Jenkins et SonarQube, sous le chemin `/nexus`.

#### À quoi sert Nexus dans notre chaîne ?
Nexus est l'entrepôt de fichiers de la CI/CD, il sert à deux choses :
- **Fournir les bibliothèques à Maven.** Maven est l'outil qui construit un projet Java : il compile le code, lance les tests et fabrique le `.jar`. Il télécharge les bibliothèques listées dans le `pom.xml` depuis Maven Central. Avec Nexus, le dépôt `maven-central` est un **proxy** : il va les chercher une seule fois sur Internet, les garde, puis les redonne aux builds suivants (plus rapide, et on ne dépend plus d'un site extérieur à chaque build).
- **Garder nos propres builds.** Jenkins déposera le `.jar` de Truitteur dans Nexus avec un numéro de version. On saura toujours quelle version part en prod et on pourra revenir en arrière.

Dans la chaîne : Jenkins lance les étapes, Maven construit, SonarQube juge le code, Nexus stocke.

#### Vérifications avant de commencer
Après le redémarrage de la VM, les 5 services (`jenkins`, `nginx`, `fail2ban`, `sonarqube`, `postgresql`) sont `active`. Il reste 12 Gio de mémoire disponibles et 55 Go de disque, ce qui suffit pour Nexus (qui prend environ 2,7 Go de mémoire Java).

![Services actifs](captures/92-nexus-services-actifs.png)
![Mémoire et disque](captures/93-nexus-ressources-vm.png)

#### Téléchargement et vérification
J'ai pris la version **3.99.0-15** (Linux x86-64) sur le site de Sonatype [7]. J'ai d'abord vérifié que le lien répond (`HTTP/2 200`), puis téléchargé l'archive (432 Mo) et comparé son empreinte **sha256** avec celle publiée par Sonatype : elles sont identiques, donc l'archive n'est ni corrompue ni modifiée.

![Lien valide](captures/94-nexus-lien-telechargement.png)
![Téléchargement](captures/96-nexus-telechargement.png)
![Empreinte publiée par Sonatype](captures/97-nexus-empreinte-sha256-fichier.png)
![Comparaison des deux empreintes](captures/98-nexus-empreinte-sha256-comparaison.png)

#### Utilisateur dédié et installation
Comme pour SonarQube, Nexus tourne avec un compte système `nexus` : sans dossier personnel et avec le shell `nologin`, personne ne peut s'y connecter. J'ai décompressé l'archive dans `/opt`, ce qui crée deux dossiers :
- `nexus-3.99.0-15` : le programme ;
- `sonatype-work` : les **données** de Nexus (dépôts, base interne, journaux). Il porte le nom de l'éditeur, **Sonatype**, qui n'a rien à voir avec SonarSource, l'éditeur de SonarQube. Programme et données sont séparés pour pouvoir mettre à jour l'un sans toucher l'autre.

Ensuite, `chown -R nexus:nexus` leur donne comme propriétaire l'utilisateur `nexus` [7].

![Utilisateur nexus](captures/95-nexus-utilisateur-systeme.png)
![Décompression dans /opt](captures/99-nexus-decompression-opt.png)
![Propriétaire des dossiers](captures/100-nexus-droits-opt.png)

#### Mémoire et Java
Le fichier `nexus.vmoptions` fixe la mémoire Java à environ 2,7 Go (`-Xms2703m -Xmx2703m`). J'ai gardé cette valeur par défaut, calculée pour ce genre de machine [8]. Autre point utile : l'archive contient **son propre JDK** (un Temurin 25 dans `/opt/nexus-3.99.0-15/jdk/`). Nexus ne dépend donc ni de Java 17 (celui du projet), ni de Java 21 (celui de Jenkins et SonarQube), et il n'y a rien à régler de ce côté.

![Options de mémoire](captures/101-nexus-options-memoire.png)

#### Configuration
Dans `/opt/sonatype-work/nexus3/etc/nexus.properties`, créé avec l'utilisateur `nexus`, j'ai mis trois lignes :
- `application-host=127.0.0.1` : Nexus n'écoute qu'en local, comme Jenkins et SonarQube ;
- `application-port=8081` : le port par défaut, non ouvert dans le pare-feu ;
- `nexus-context-path=/nexus` : Nexus répond sous `/nexus/`, comme SonarQube sous `/sonar/` (un seul nom de domaine pour les trois outils).

![Dossier de réglages](captures/102-nexus-dossier-reglages.png)
![Les trois réglages](captures/103-nexus-reglages-properties.png)

#### Service systemd
J'ai écrit [`nexus.service`](cicd/nexus/nexus.service) : utilisateur `nexus`, limite de fichiers ouverts à 65536 (Nexus en ouvre beaucoup) et 10 minutes de délai de démarrage (le premier lancement est long). Cette fois, j'ai utilisé `systemctl enable --now` : le service est activé au démarrage et lancé en même temps. Pour SonarQube, j'avais oublié l'activation. Après environ une minute, le service est `active (running)` et Nexus répond `200` en local sur `/nexus/`.

![Fichier du service et droits](captures/104-nexus-service-droits.png)
![Activation du service](captures/105-nexus-service-activation.png)
![Statut et réponse 200](captures/106-nexus-service-statut-et-reponse.png)

#### Branchement dans nginx
Même méthode que pour SonarQube : un petit fichier [`cicd/nginx/nexus.conf`](cicd/nginx/nexus.conf) dans `/etc/nginx/snippets/`, inclus dans le serveur de Jenkins par une ligne `include`, après une sauvegarde du fichier d'origine. La différence est `client_max_body_size 1g` : la limite générale du serveur est de 10 Mo, et nginx refuserait (erreur `413`) les `.jar` envoyés par Maven. Elle s'applique seulement à `/nexus/`, Jenkins et SonarQube gardent leur limite de 10 Mo. Après `nginx -t` puis `reload`, le test HTTPS depuis la VM répond `200 OK`.

![Fichier nginx de Nexus](captures/107-nexus-nginx-snippet.png)
![Branchement dans nginx](captures/108-nexus-nginx-branchement.png)
![Test nginx et réponse HTTPS](captures/109-nexus-nginx-test-https.png)

#### Premier accès et sécurité
- Le mot de passe initial de `admin` est généré au premier démarrage dans un fichier sur la VM (`admin.password`). Je l'ai lu avec `sudo cat` et je n'en ai fait aucune capture.
- Je me suis connecté en HTTPS, puis l'assistant m'a fait changer le mot de passe (un mot de passe fort, que je n'utilise nulle part ailleurs).
- À l'étape « Anonymous Access », j'ai choisi **Disable anonymous access** : il faut un compte pour lire les dépôts. J'ai vérifié ensuite dans Security > Anonymous Access que la case est bien décochée.
- À la dernière étape (adresse publique), j'ai laissé les valeurs par défaut : « Accept reverse proxy headers » reste cochée, ce qui est sans risque puisque Nexus n'est joignable que par notre nginx.

![Page de connexion](captures/110-nexus-page-connexion.png)
![Assistant : accès anonyme désactivé](captures/111-nexus-assistant-acces-anonyme.png)
![Assistant : adresse publique](captures/112-nexus-assistant-adresse-publique.png)
![Tableau de bord](captures/113-nexus-tableau-de-bord.png)
![Accès anonyme désactivé](captures/114-nexus-acces-anonyme-desactive.png)

#### Vérifications de santé de Nexus
Le tableau de bord indiquait 2 contrôles « Unhealthy ». Dans Support > Status, il en restait **un seul** : « Default Secret Encryption Key » (Nexus chiffre certains secrets de sa configuration avec une clé par défaut, la même pour toutes les installations). Le second, très probablement « Default Admin Credentials », était repassé au vert après le changement du mot de passe (je ne l'ai pas vérifié directement). Je laisse le premier pour l'instant : je ne stocke aucun secret dans Nexus et il n'écoute qu'en local. Je le corrigerai plus tard, avec la documentation de la version 3.99.

![Vérifications de santé](captures/115-nexus-verifications-etat.png)

#### Les dépôts Maven déjà présents
Nexus a créé 7 dépôts par défaut. Seuls les 4 dépôts Maven nous servent (les 3 dépôts NuGet, pour .NET, sont inutiles ici). Dans la vue « Browse », ils n'apparaissaient pas au début parce qu'un filtre « NuGet » était actif : il faut le changer.

| Dépôt | Type | Rôle |
|-------|------|------|
| `maven-central` | Proxy | Cache de Maven Central |
| `maven-releases` | Hosted | Nos versions finales |
| `maven-snapshots` | Hosted | Nos versions en cours (`-SNAPSHOT`) |
| `maven-public` | Group | Regroupe les trois autres : c'est l'adresse que Maven utilisera |

La version gratuite (Community Edition) est limitée à 40 000 composants, très au-dessus de nos besoins : le compteur affiche 0 pour l'instant.

![Les 4 dépôts Maven](captures/116-nexus-depots-maven.png)

#### Fichiers du dépôt
- [`cicd/nexus/nexus.service`](cicd/nexus/nexus.service) → `/etc/systemd/system/nexus.service`
- [`cicd/nexus/nexus.properties`](cicd/nexus/nexus.properties) → `/opt/sonatype-work/nexus3/etc/nexus.properties`
- [`cicd/nginx/nexus.conf`](cicd/nginx/nexus.conf) → `/etc/nginx/snippets/nexus.conf`
- [`cicd/nginx/jenkins`](cicd/nginx/jenkins) mis à jour avec la ligne `include snippets/nexus.conf;`
- Les mots de passe et les données de Nexus (`sonatype-work`) restent sur la VM et ne sont **pas** sur GitHub.

#### Mes tests
| Test | Ce que j'attends | Résultat |
|------|------------------|----------|
| `sha256sum` de l'archive | Identique à celle de Sonatype | ✅ |
| `systemctl status nexus` | `active (running)`, `enabled` | ✅ |
| `curl http://127.0.0.1:8081/nexus/` | `200` | ✅ |
| `sudo nginx -t` | syntaxe OK | ✅ |
| `curl -sI https://<nom>/nexus/` (en local) | `200 OK` | ✅ |
| Navigateur → `/nexus/` | Page de connexion en HTTPS | ✅ |
| Security > Anonymous Access | Case décochée | ✅ |
| Support > Status | 1 seul contrôle en rouge (clé de chiffrement) | ⚠️ connu |

#### Les problèmes que j'ai eus
- **Vue « Browse » incomplète** : seuls les dépôts NuGet s'affichaient. C'était un filtre de format actif, pas un problème de Nexus.
- **Ligne oubliée dans `nexus.properties`** : j'avais fait les lignes `host` et `port` mais pas `nexus-context-path` ; je l'ai vu en relisant le fichier avec `cat`. Sans elle, nginx n'aurait pas trouvé Nexus sous `/nexus/`.
- **`daemon-reload` oublié** après avoir créé le service : à lancer avant `enable --now`.

#### Ce qu'il me reste à faire
- Créer dans Nexus un compte dédié à Jenkins, avec seulement les droits nécessaires (Jenkins n'utilisera jamais `admin`).
- Régler la clé de chiffrement par défaut.
- Relier Jenkins à SonarQube (jeton d'analyse, plugin) et à Nexus, puis écrire le `Jenkinsfile` dans `pipeline/` en fixant `JAVA_HOME` sur Java 17.

### Étape 7 (CI/CD) – Relier Jenkins à SonarQube et à Nexus

Dans cette étape, je prépare Jenkins pour le futur pipeline : il doit pouvoir envoyer ses analyses à SonarQube et déposer ses fichiers dans Nexus.

#### SonarQube
Je vérifie d'abord que l'authentification est bien obligatoire (*Force user authentication*, activée par défaut).

![Authentification obligatoire dans SonarQube](captures/117-sonarqube-force-authentication.png)

Puis je crée un **jeton d'analyse** (My Account > Security). Il sert à Jenkins à la place d'un mot de passe, et il ne s'affiche qu'une seule fois : je l'ai donc rangé directement dans un gestionnaire de mots de passe.

![Page des jetons](captures/118-sonarqube-page-tokens.png)
![Formulaire du jeton](captures/119-sonarqube-formulaire-token.png)

#### Jenkins
J'installe le plugin **SonarQube Scanner**.

![Plugin sélectionné](captures/120-jenkins-plugin-sonarqube-selection.png)
![Plugin installé](captures/121-jenkins-plugin-sonarqube-installe.png)

Je range ensuite le jeton dans les **credentials** de Jenkins (type « Secret text »), au lieu de l'écrire en clair dans un script.

![Types de credentials](captures/122-jenkins-ajout-credential-types.png)
![Formulaire du credential](captures/123-jenkins-credential-secret-text.png)
![Credential créé](captures/124-jenkins-credential-sonar-token.png)

Je déclare enfin le serveur SonarQube dans *Administrer Jenkins > System*, avec l'adresse locale `http://127.0.0.1:9000/sonar`. Jenkins et SonarQube sont sur la même VM : ils se parlent sans passer par Internet.

![Serveur SonarQube dans Jenkins](captures/125-jenkins-serveur-sonarqube.png)

#### Nexus
Le tableau de bord montre les dépôts Maven et NuGet créés avec l'installation.

![Tableau de bord Nexus](captures/126-nexus-tableau-de-bord.png)

Pour que Jenkins puisse y déposer des fichiers, je lui enregistre le compte `jenkins` (type « Nom d'utilisateur et mot de passe »). Ce compte a des droits limités : il peut déposer des artefacts mais ne peut pas administrer Nexus.

![Formulaire du credential Nexus](captures/127-jenkins-credential-nexus-formulaire.png)
![Liste des credentials](captures/128-jenkins-liste-credentials.png)

#### Ce qu'il me reste à faire
- Écrire le `Jenkinsfile` dans `pipeline/`, tester la chaîne complète (compilation, analyse, dépôt).
- Revoir les mots de passe et le jeton avant la mise en production.

### Étape 8 – La pipeline Jenkins (déploiement automatique)

**Ce que demande le sujet :** récupérer le code, vérifier si la version existe déjà dans Nexus ; si oui, la déployer depuis Nexus ; sinon, la compiler, l'analyser avec SonarQube (et s'arrêter si l'analyse échoue), la publier dans Nexus, puis déployer et vérifier que l'application fonctionne.

#### Préparation de la CI/CD
```bash
# Node.js pour compiler le site Angular
sudo apt install -y nodejs npm

# Empreinte de la prod, pour que Jenkins soit sûr de parler au bon serveur
echo 'truitteur.francecentral.cloudapp.azure.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJZUnZHtvToUVD7CG+tnXZAwRcwSqT/1zCY6g61qSQQj' | sudo tee -a /var/lib/jenkins/.ssh/known_hosts
```
Dans Jenkins, un troisième identifiant a été ajouté à côté de `sonar-token` et `nexus-jenkins` : **`gitgud`** (*Username with password*), le compte qui donne accès au code source sur le GitLab du professeur.

#### La tâche Jenkins
*Nouveau Item → Pipeline*, nommée `truitteur`, avec **Pipeline script from SCM** : Jenkins lit le fichier [`pipeline/Jenkinsfile`](pipeline/Jenkinsfile) directement dans ce dépôt GitHub (branche `main`). Modifier la pipeline revient donc à modifier ce fichier.

#### Les étapes de la pipeline

| Étape | Ce qu'elle fait |
|-------|-----------------|
| Récupération du code | Télécharge les 5 projets (`registry`, `gateway`, `authentication`, `post`, `angular-front`) depuis le GitLab, branche `master` |
| Services Java | Pour chaque service : la **version** est le numéro du dernier commit (`git rev-parse --short HEAD`). Si `service-version.jar` existe déjà dans Nexus, il est téléchargé. Sinon : compilation (`mvn package`), **analyse SonarQube** avec attente de la *Quality Gate* (la pipeline s'arrête si elle échoue), puis envoi du `.jar` dans Nexus |
| Site Angular | Même principe : si la version existe dans Nexus, elle est téléchargée ; sinon le site est compilé (`ng build`) et envoyé dans Nexus |
| Déploiement sur la prod | Avec le compte `deploy` (étape 6) : copie des 4 `.jar` dans `/opt/truitteur`, du site dans `/var/www/truitteur`, puis redémarrage des 4 services |
| Vérification | Attend 1 minute puis vérifie que le site répond en HTTPS |

Quelques choix :
- **Rien n'est compilé deux fois** : si personne n'a modifié un service, la pipeline réutilise le `.jar` déjà validé et rangé dans Nexus ;
- **Aucun secret dans le Jenkinsfile** : les mots de passe et le jeton restent dans les *credentials* de Jenkins (`withCredentials`, `withSonarQubeEnv`), qui les masquent dans les journaux (`****`) ;
- **Java 17** : Jenkins tourne avec Java 21 (étape 4 CI/CD), mais la pipeline force `JAVA_HOME` sur Java 17, la version demandée par le projet ;
- **Adresse de l'API** : le fichier `environment.prod.ts` du site ne contenait pas l'adresse de l'API (`api_host`). La pipeline la fixe à `""` : le site appelle alors `/authentication/…` et `/post/…` sur le même nom de domaine, et nginx les transmet à la gateway (étape 4).

#### Problèmes rencontrés
- Les projets du GitLab sont sur la branche **`master`**, pas `main` : corrigé dans le Jenkinsfile ;
- `mvn sonar:sonar` : `No plugin found for prefix 'sonar'`. Les projets ne déclarent pas le plugin SonarQube, Maven ne savait donc pas à quoi correspond `sonar`. Corrigé en écrivant son nom complet : `org.sonarsource.scanner.maven:sonar-maven-plugin:sonar`.

#### Test de bout en bout
Le build **#2** passe toutes les étapes (`Finished: SUCCESS`). Sur le site, on peut créer un compte, se connecter et publier un message :

![Truitteur en ligne](captures/129-truitteur-application-en-ligne.png)

Le message a fait tout le trajet : navigateur → nginx (HTTPS) → gateway → service `post` → PostgreSQL.

## Améliorations possibles (bonus)

Ajouts encore possibles :
- **NSG** : n'autoriser le port 22 de la prod que depuis nos adresses IP et celle de la CI/CD ;
- **iptables** : rejeter les paquets incohérents (`INVALID`) ;
- **En-têtes de sécurité HTTP** dans nginx (`X-Frame-Options`, `X-Content-Type-Options`…) et blocage des pages techniques de Spring Boot (`/actuator`) ;
- **Isolation du service systemd** : options supplémentaires (`PrivateDevices`, `ProtectKernelTunables`…) mesurables avec `systemd-analyze security` ;
- **Cryptographie post-quantique** pour HTTPS, quand Debian la proposera.

## Sources

[1] Debian, « Debian "bookworm" Release Information ». [En ligne]. Disponible : https://www.debian.org/releases/bookworm/

[2] Microsoft, « Azure for Students ». [En ligne]. Disponible : https://azure.microsoft.com/en-us/pricing/offers/ms-azr-0170p/

[3] Jenkins, « Installing Jenkins : Linux ». [En ligne]. Disponible : https://www.jenkins.io/doc/book/installing/linux/

[4] Eclipse Adoptium, « Installing Eclipse Temurin on Linux ». [En ligne]. Disponible : https://adoptium.net/installation/linux/

[5] Let's Encrypt, « Expiration Notification Service Has Ended », 2025. [En ligne]. Disponible : https://letsencrypt.org/2025/06/26/expiration-notification-service-has-ended.html

[6] SonarSource, « SonarQube Community Build Documentation ». [En ligne]. Disponible : https://docs.sonarsource.com/sonarqube-community-build/

[7] Sonatype, « Installation Methods », *Sonatype Nexus Repository Documentation*. [En ligne]. Disponible : https://help.sonatype.com/repomanager3/installation/installation-methods

[8] Sonatype, « Sonatype Nexus Repository System Requirements ». [En ligne]. Disponible : https://help.sonatype.com/repomanager3/installation/system-requirements

[9] Linuxize, « SSH Hardening Guide: Best Practices for Linux Servers ». [En ligne]. Disponible : https://linuxize.com/post/ssh-hardening-best-practices/

[10] Virtua.cloud, « SSH Hardening on a Linux VPS: Complete sshd_config Security Guide ». [En ligne]. Disponible : https://www.virtua.cloud/learn/en/tutorials/ssh-security-config-linux-vps

[11] Debian, « sshd_config(5) », *Debian Manpages*. [En ligne]. Disponible : https://manpages.debian.org/sshd_config

[12] Debian, « PeriodicUpdates », *Debian Wiki*. [En ligne]. Disponible : https://wiki.debian.org/PeriodicUpdates

[13] Canonical, « Automatic updates », *Ubuntu Server documentation*. [En ligne]. Disponible : https://documentation.ubuntu.com/server/how-to/software/automatic-updates

[14] Debian, « iptables », *Debian Wiki*. [En ligne]. Disponible : https://wiki.debian.org/iptables

[15] UpCloud, « How to configure iptables on Debian ». [En ligne]. Disponible : https://upcloud.com/community/tutorials/configure-iptables-debian/

[16] Microsoft, « What is IP address 168.63.129.16? », *Microsoft Learn*. [En ligne]. Disponible : https://learn.microsoft.com/azure/virtual-network/what-is-ip-address-168-63-129-16

[17] HowtoForge, « Using fail2ban on Debian 12 ». [En ligne]. Disponible : https://www.howtoforge.com/using-fail2ban-on-debian-12/

[18] fail2ban, « fail2ban does not start on some debian/ubuntu systems – backend should probably be set to systemd », issue #3292, *GitHub*. [En ligne]. Disponible : https://github.com/fail2ban/fail2ban/issues/3292

[19] Debian, « PostgreSql », *Debian Wiki*. [En ligne]. Disponible : https://wiki.debian.org/PostgreSql

[20] IONOS, « How to install PostgreSQL on Debian 13 », *Digital Guide*. [En ligne]. Disponible : https://www.ionos.com/digitalguide/server/configuration/how-to-install-postgresql-on-debian-13/

[21] F5 NGINX, « NGINX Reverse Proxy », *NGINX Documentation*. [En ligne]. Disponible : https://docs.nginx.com/nginx/admin-guide/web-server/reverse-proxy/

[22] DigitalOcean, « How To Configure Nginx as a Reverse Proxy ». [En ligne]. Disponible : https://www.digitalocean.com/community/tutorials/how-to-configure-nginx-as-a-reverse-proxy

[23] DigitalOcean, « How To Secure Nginx with Let's Encrypt on Debian 11 ». [En ligne]. Disponible : https://www.digitalocean.com/community/tutorials/how-to-secure-nginx-with-let-s-encrypt-on-debian-11

[24] Spring, « Installing Spring Boot Applications », *Spring Boot Reference Documentation*. [En ligne]. Disponible : https://docs.spring.io/spring-boot/how-to/deployment/installing.html

[25] S. Willison, « Enabling a user to execute a specific command as root without a password », *TIL*. [En ligne]. Disponible : https://til.simonwillison.net/linux/allow-sudo-without-password-specific-command

[26] OpenBSD, « sshd(8) – AUTHORIZED_KEYS FILE FORMAT », *OpenBSD manual pages*. [En ligne]. Disponible : https://man.openbsd.org/sshd

[27] Microsoft, « Create network security group rules », *Microsoft Learn*. [En ligne]. Disponible : https://learn.microsoft.com/training/modules/configure-network-security-groups/5-create-network-security-groups-rules
