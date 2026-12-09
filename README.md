# DevSecOps – Truitteur

Projet de l'unité CYB_4201A (ESIEE Paris) : sécuriser toute la chaîne de développement de **Truitteur**, une application Java 17 / Spring Boot à exposer sur le web.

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
| `prod` | Production | SSH, iptables, JRE 17, PostgreSQL 15, nginx (reverse proxy), service systemd |
| `cicd` | Intégration / livraison continue | SSH, iptables, Jenkins, SonarQube, Nexus 3, Maven, JDK 17, git, nginx (reverse proxy) |

Hébergement : Azure for Students (une VM par compte étudiant), Debian 12 x86_64. Détails et justification : voir l'étape 0.

_Schéma d'architecture à ajouter._

## Organisation du dépôt

| Dossier | Contenu |
|---------|---------|
| `prod/` | Fichiers de configuration du serveur de production (sshd, iptables, nginx, systemd…) |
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
| Prod | En cours (services installés, application à déployer) | Lucien |
| Serveur CI/CD | En cours (SSH, pare-feu, Java, Jenkins, nginx/HTTPS, SonarQube et Nexus faits et reliés à Jenkins ; pipeline à écrire) | Ayoub |
| Jenkins | En cours (installé et accessible en HTTPS ; plugin SonarQube, serveur SonarQube et accès Nexus configurés ; pipeline à écrire) | Ayoub |
| Sonar | En cours (installé et accessible en HTTPS sous /sonar, mot de passe admin changé, jeton d'analyse créé et relié à Jenkins ; projet à créer) | Ayoub |
| Nexus | En cours (installé et accessible en HTTPS sous /nexus, mot de passe admin changé, accès anonyme désactivé, compte Jenkins créé et relié à Jenkins ; mots de passe à revoir avant la prod) | Ayoub |
| Pipeline | À faire | Ayoub |
| Analyse | À faire | Steven / Lucas |
| Déploiement | À faire | Tous |

Statuts possibles : À faire · Commencé · En cours · À faire vérifier · Validé · Terminé

## Journal de bord

### Étape 0 – Choix de l'hébergement et du système

**Statut : VM de production créée (Azure, France Central). VM CI/CD créée et connexion SSH testée.**

#### Ce dont on a besoin
Deux serveurs Linux sans interface graphique, accessibles depuis Internet :

| VM | Rôle | Taille visée | Hébergée sur le compte de |
|----|------|--------------|---------------------------|
| `truitteur-prod` | Production | 2 vCPU, 8 Go de RAM (Standard_D2as_v7, Spot), disque 64 Go SSD Standard | Lucien |
| `truitteur-cicd` | CI/CD (Jenkins, SonarQube, Nexus) | 2 vCPU, 16 Go de RAM (Standard_E2as_v7, Spot), disque 64 Go | Ayoub |

La VM CI/CD a besoin de plus de mémoire : SonarQube et Nexus consomment chacun 2 à 4 Go.

#### Première tentative : Oracle Cloud (abandonnée)
Oracle Cloud Infrastructure (OCI) est le cloud public d'Oracle, en mode *IaaS* (on loue des VM, du stockage et du réseau, et on gère nous-mêmes le système). Son offre *Always Free* était la plus généreuse : 4 cœurs ARM, 24 Go de RAM et 200 Go de disque gratuits sans limite de durée [1].

Ce que nous avons fait :
1. Création du compte (région France Central – Paris), possible sans carte bancaire grâce à l'adresse e-mail de l'école ;
2. Import de l'image officielle Debian 12 *genericcloud arm64* (Debian n'est pas dans les images de base d'Oracle) : dépôt dans un *bucket* Object Storage, puis import en image personnalisée, en passant le firmware en **UEFI_64** (obligatoire pour les processeurs ARM) ;
3. Création du réseau avec l'assistant VCN (*VCN with Internet Connectivity*) : le formulaire de création de VM ne permettait pas d'attribuer une IP publique sur un subnet créé à la volée ;
4. Création de la VM : **échec « Out of capacity »**. La région Paris (un seul *availability domain*) n'avait plus de processeurs ARM gratuits disponibles.

![Console Oracle Cloud](captures/01-oracle-console-accueil.png)
![Image Debian déposée dans le bucket](captures/02-oracle-bucket-image-debian.png)
![Image personnalisée en UEFI_64](captures/03-oracle-image-debian-uefi.png)
![Réseau virtuel créé](captures/04-oracle-vcn.png)
![Erreur de capacité à la création de la VM](captures/05-oracle-erreur-out-of-capacity.png)

Pour débloquer la situation, Oracle propose de passer le compte en *Pay As You Go* (comptes prioritaires sur la capacité). Nous l'avons écarté : cela demande une carte bancaire avec une pré-autorisation de 100 $ [4], et Oracle ne permet pas de plafonner les dépenses (les budgets envoient seulement des alertes). Le compte Oracle est conservé, il ne coûte rien.

#### Choix retenu : Azure for Students
| Plateforme | Offre | Limites pour notre projet |
|------------|-------|---------------------------|
| **Azure for Students** | 100 $ de crédits par étudiant sur 12 mois, **sans carte bancaire** [3] | Crédits limités : il faut éteindre les VM quand on ne travaille pas |
| Oracle Cloud (Always Free) | 4 OCPU ARM + 24 Go + 200 Go, gratuit sans limite de durée [1] | Pas de capacité disponible à Paris ; déblocage payant |
| AWS / Google Cloud | Petites VM gratuites (≈1 Go de RAM) | Insuffisant, carte bancaire obligatoire |
| DigitalOcean (GitHub Student Pack) | Offre étudiante arrêtée en juillet 2026 | Plus disponible |

Pourquoi Azure for Students :
- **Aucun risque de facturation** : sans carte bancaire, l'abonnement est simplement désactivé quand les crédits sont épuisés [3] ;
- **Disponible immédiatement**, sans problème de capacité ;
- **Processeurs x86** : aucun doute de compatibilité pour SonarQube et Nexus ;
- **Une VM par compte** : la prod est sur le compte de Lucien et la CI/CD sur celui d'Ayoub, soit 200 $ de crédits au total (Steven et Lucas gardent leurs 100 $ en réserve).

Gestion des crédits (≈0,094 $/h pour une B2ms et ≈0,19 $/h pour une B4ms à France Central [5]) :
- les VM sont **arrêtées (désallouées) quand on ne travaille pas** : le calcul n'est alors plus facturé, seul le disque l'est ;
- un **arrêt automatique** est programmé chaque soir ;
- estimation pour ~100 h d'utilisation : ≈10 $ (prod) et ≈20 $ (CI/CD), disques compris.

#### Les contraintes des abonnements Azure for Students
La création de la VM a demandé plusieurs essais. Nous avons analysé l'abonnement avec Azure Cloud Shell (Azure CLI) :

1. **Régions autorisées** : une stratégie Azure (*Allowed resource deployment regions*) limite les déploiements à 5 régions : Austria East, Denmark East, Norway East, France Central et Germany West Central ;
2. **Quota global** : 6 cœurs par région (`cores`), plus 3 cœurs pour les VM Spot (`lowPriorityCores`) ;
3. **Blocage croisé** :
   - les familles qui ont un quota (B, Bsv2, Dv3, Dv4, Ev3…) sont marquées `NotAvailableForSubscription` dans toutes les régions autorisées ;
   - les familles réellement disponibles (dernière génération **v7**) ont un quota standard de **0**.

Impossible donc de créer une VM « classique ». La solution retenue est une **VM Spot** : elle utilise la capacité inutilisée d'Azure, à prix fortement réduit, et consomme le quota Spot (3 cœurs) au lieu du quota de la famille.

| Paramètre | Valeur |
|-----------|--------|
| Taille | `Standard_D2as_v7` (2 vCPU AMD, 8 Go) |
| Région | France Central |
| Image | Debian 12 Gen2 (`Debian:debian-12:12-gen2:latest`) |
| Disque | 64 Go, SSD Standard |
| Priorité | Spot, prix max = prix normal (`--max-price -1`), éviction = *Deallocate* |
| Accès | Clé SSH uniquement (utilisateur `lucien`), port 22 ouvert dans le NSG |
| Arrêt automatique | 23h (heure de Paris), notification par e-mail |

Conséquence à connaître : Azure peut **reprendre une VM Spot** s'il a besoin de la capacité. Avec la politique *Deallocate*, la VM est seulement arrêtée et son disque est conservé : il suffit de la redémarrer. Pour un projet de cours, ce risque est acceptable.

Vérification après création (connexion SSH avec la clé, puis `cat /etc/os-release && free -h && df -h /`) : Debian 12 (bookworm), 7,8 Gio de RAM, disque NVMe de 63 Go.

![VM truitteur-prod dans le portail Azure](captures/06-azure-vm-prod.png)
![Vérification de la VM en SSH](captures/07-ssh-prod-verification.png)

Le script [`prod/creer-vm-azure.sh`](prod/creer-vm-azure.sh) permet de recréer la VM à l'identique.

#### Création de la VM CI/CD

J’ai créé la VM CI/CD sur Azure for Students, en France Central. Elle tourne sous Debian 12 sur une instance Spot avec 2 vCPU, 16 Gio de RAM et un SSD de 64 Gio.

J’ai configuré l’accès par clé SSH et limité le port 22 à mon adresse IP dans Azure. J’ai testé la connexion depuis PowerShell et j’ai pu ouvrir un terminal sur la VM. Après le test, j’ai arrêté la VM depuis Azure pour économiser les crédits.

![Test de connexion SSH à la VM CI/CD](captures/08-ssh-cicd-verification.png)

La prochaine étape sera de vérifier les réglages SSH sur Debian, puis de configurer iptables.

#### Pourquoi Debian 12 ?
- **Les versions demandées par le sujet sont dans les dépôts officiels** : Debian 12 fournit directement OpenJDK 17 et PostgreSQL 15. Debian 13 fournit des versions plus récentes (Java 21, PostgreSQL 17) et nous obligerait à ajouter des dépôts tiers, ce qui élargit la chaîne de confiance ;
- **Toujours maintenue** : le support standard de Debian 12 s'est terminé en juillet 2026, mais elle reçoit les correctifs de sécurité de l'équipe LTS jusqu'au 30 juin 2028 [2]. Cela couvre largement la durée du projet ;
- **Distribution stable et répandue** sur les serveurs, publiée officiellement par Debian sur Azure.

#### Pourquoi sans interface graphique ?
- **Surface d'attaque réduite** : moins de paquets installés, donc moins de failles potentielles et moins de mises à jour ;
- **Moins de ressources consommées**, laissées aux services du projet ;
- **Administration uniquement par SSH**, ce qui est la norme pour un serveur et permet de tout scripter (réinstallation rapide).

### Étape 1 – Sécurisation de l'accès SSH (serveur de production)

**Statut : validé sur `truitteur-prod`.**

#### Objectif
Le sujet demande « une connexion SSH configurée de manière sécurisée (pas d'accès au compte root, interdiction d'utiliser un mot de passe, connexion par clé SSH…) ». SSH est la seule porte d'administration du serveur : c'est la première chose qu'un attaquant essaie de forcer (bruteforce de mots de passe, connexion en root).

#### Ce que nous avons mis en place
| Mesure | Pourquoi |
|--------|----------|
| Clé SSH **ed25519 protégée par passphrase** | Algorithme moderne. La clé seule ne suffit pas : en cas de vol du fichier, il faut aussi la passphrase |
| `PermitRootLogin no` | root existe sur toutes les machines : c'est le premier compte visé. On se connecte avec un utilisateur nominatif puis `sudo` (traçabilité) |
| `PasswordAuthentication no`, `KbdInteractiveAuthentication no`, `AuthenticationMethods publickey` | Rend le bruteforce de mots de passe impossible |
| `AllowUsers lucien` | Liste blanche des comptes autorisés (le compte de déploiement sera ajouté plus tard) |
| `MaxAuthTries 3`, `LoginGraceTime 30`, `MaxStartups 10:30:60` | Limite les tentatives et les connexions non authentifiées simultanées |
| `X11Forwarding`, `AllowAgentForwarding`, `AllowTcpForwarding`, `PermitTunnel` à `no` | Fonctions inutiles sur un serveur : elles pourraient servir de rebond à un attaquant |
| `ClientAliveInterval 300` + `ClientAliveCountMax 2` | Coupe les sessions abandonnées après 10 minutes |
| **fail2ban** (jail `sshd`) | Bannit pendant 1 h une IP qui échoue 5 fois en 10 min |
| **unattended-upgrades** | Installe automatiquement les correctifs de sécurité Debian chaque jour |

Nous n'avons pas modifié `/etc/ssh/sshd_config` : la configuration est dans un fichier séparé, `/etc/ssh/sshd_config.d/00-hardening.conf`. Avec OpenSSH, la **première** valeur lue l'emporte, et le préfixe `00-` garantit que nos réglages passent avant ceux d'Azure/cloud-init (`50-cloud-init.conf`).

Sur Debian 12, les journaux d'authentification ne sont plus dans `/var/log/auth.log` mais dans *journald* : fail2ban doit donc utiliser `backend = systemd` (et le paquet `python3-systemd`).

#### Fichiers
- [`prod/ssh/00-hardening.conf`](prod/ssh/00-hardening.conf) → `/etc/ssh/sshd_config.d/00-hardening.conf`
- [`prod/fail2ban/jail.local`](prod/fail2ban/jail.local) → `/etc/fail2ban/jail.local`
- [`prod/apt/20auto-upgrades`](prod/apt/20auto-upgrades) → `/etc/apt/apt.conf.d/20auto-upgrades`
- [`prod/setup-prod.sh`](prod/setup-prod.sh) : réapplique toute l'étape sur une VM neuve

#### Méthode et précautions
1. Vérification de la syntaxe avant application : `sudo sshd -t && sudo systemctl reload ssh` (`reload` ne coupe pas les sessions ouvertes) ;
2. Une **session SSH gardée ouverte** pendant les tests, pour ne pas perdre l'accès en cas d'erreur ;
3. Raccourci côté poste client dans `~/.ssh/config` (`Host prod`) : la connexion se fait avec `ssh prod`.

#### Ajout d'un second poste d'administration (une clé par poste)
Pour administrer la prod depuis un autre ordinateur (Fedora), nous n'avons **pas copié la clé privée** existante : une nouvelle paire de clés a été générée sur ce poste (`ssh-keygen -t ed25519 -C "lucien-fedora"`, avec passphrase), et seule la **clé publique** a été ajoutée à la VM.

Comme la VM n'accepte que les clés déjà enregistrées, l'ajout s'est fait **sans SSH**, depuis le portail Azure : *VM → Opérations → Exécuter une commande → RunShellScript*. Cette fonction passe par l'agent Azure (d'où l'importance de l'avoir autorisé dans iptables, voir étape 2) :
```bash
echo 'ssh-ed25519 AAAA... lucien-fedora' >> /home/lucien/.ssh/authorized_keys
```

![Ajout de la clé via « Exécuter une commande »](captures/26-azure-run-command-ajout-cle-fedora.png)

Vérification depuis le nouveau poste : `ssh prod` fonctionne, et le fichier `authorized_keys` contient bien les deux clés :
```
lucien@truitteur-prod:~$ awk '{print NR": "$1" ... "$NF}' ~/.ssh/authorized_keys
1: ssh-ed25519 ... lucien-truitteur
2: ssh-ed25519 ... lucien-fedora
```

Pourquoi une clé par poste :
- une clé privée ne quitte jamais la machine où elle a été créée (pas de copie par clé USB, mail ou cloud) ;
- si un poste est perdu ou compromis, on supprime **uniquement sa ligne** dans `authorized_keys`, sans toucher aux autres accès ;
- le commentaire de chaque clé (`lucien-truitteur`, `lucien-fedora`) indique à quel poste elle appartient.

#### Tests de validation
| Test (depuis le poste client) | Résultat attendu | Résultat |
|-------------------------------|------------------|----------|
| `ssh prod` (clé + passphrase) | Connexion | ✅ Connexion |
| `ssh -o PubkeyAuthentication=no prod` (mot de passe) | Refus | ✅ `Permission denied (publickey)` |
| `ssh -i ~/.ssh/truitteur root@<IP>` | Refus | ✅ `Permission denied (publickey)` |
| `sudo fail2ban-client status sshd` | Jail active | ✅ Jail `sshd` active, filtre journald |
| `sudo unattended-upgrades --dry-run --debug` | Pas d'erreur | ✅ Exécution sans erreur, aucun paquet en attente |

![Connexion par mot de passe refusée](captures/08-ssh-test-mot-de-passe-refuse.png)
![Connexion root refusée](captures/09-ssh-test-root-refuse.png)

Configuration **effectivement appliquée** par le serveur (`sshd -T` affiche la configuration finale après lecture de tous les fichiers) et état de fail2ban :

![Configuration SSH effective et jail fail2ban](captures/10-ssh-config-effective-fail2ban.png)

<details>
<summary>Sortie de l'installation de fail2ban et unattended-upgrades</summary>

```
lucien@truitteur-prod:~$ sudo systemctl enable --now fail2ban
Synchronizing state of fail2ban.service with SysV service script with /lib/systemd/systemd-sysv-install.
Executing: /lib/systemd/systemd-sysv-install enable fail2ban
lucien@truitteur-prod:~$ sudo systemctl restart fail2ban
lucien@truitteur-prod:~$ sudo fail2ban-client status sshd
Status for the jail: sshd
|- Filter
|  |- Currently failed: 0
|  |- Total failed:     0
|  `- Journal matches:  _SYSTEMD_UNIT=sshd.service + _COMM=sshd
`- Actions
   |- Currently banned: 0
   |- Total banned:     0
   `- Banned IP list:
lucien@truitteur-prod:~$ sudo apt install -y unattended-upgrades apt-listchanges
unattended-upgrades is already the newest version (2.9.1+nmu3).
apt-listchanges is already the newest version (3.24).
lucien@truitteur-prod:~$ sudo unattended-upgrades --dry-run --debug 2>&1 | tail -5
fetch.run() result: 0
Packages blacklist due to conffile prompts: []
No packages found that can be upgraded unattended and no pending auto-removals
The list of kept packages can't be calculated in dry-run mode.
```
</details>

#### Problème rencontré
Des avertissements `perl: warning: Setting locale failed` apparaissent lors des commandes `apt`/`systemctl`. Cause : le client SSH transmet ses variables de langue (`LC_TIME=fr_FR.UTF-8`…) alors que la locale française n'est pas installée sur le serveur. Sans conséquence ; correction possible en générant la locale `fr_FR.UTF-8` sur le serveur.

### Étape 2 – Pare-feu iptables (serveur de production)

**Statut : validé sur `truitteur-prod`.**

#### Objectif
Le sujet demande « un pare-feu iptables le moins permissif possible (tout en DROP et on n'autorise en entrée et sortie que ce dont on a besoin) ». Filtrer aussi la **sortie** limite ce qu'un attaquant peut faire s'il compromet l'application : impossible d'ouvrir un *reverse shell* vers un port arbitraire, d'exfiltrer des données en SSH ou de rebondir vers d'autres machines.

#### Politique retenue
| Sens | Autorisé | Justification |
|------|----------|---------------|
| Entrée | TCP 22 (SSH) | Administration ; déjà protégé par clé SSH + fail2ban |
| Entrée | TCP 80 et 443 | Exposition de l'application via nginx (étape suivante) |
| Sortie | TCP 80 et 443 | Mises à jour `apt` (les miroirs Debian n'ont pas d'IP fixe) |
| Sortie | DNS (UDP/TCP 53) **uniquement vers 168.63.129.16** | Le résolveur DNS d'Azure : aucun autre serveur DNS n'est joignable (limite l'exfiltration par DNS) |
| Sortie | UDP 123 | Synchronisation de l'heure (NTP) |
| Sortie | ICMP *echo-request* | Ping de diagnostic (le ping **entrant** reste bloqué) |
| Entrée/Sortie | DHCP (UDP 67/68), WireServer `168.63.129.16` (TCP 80, 32526), IMDS `169.254.169.254` (TCP 80) | **Services internes Azure** : sans eux, la VM ne renouvelle plus son adresse réseau et l'agent Azure ne fonctionne plus |
| Entrée/Sortie | Interface `lo` | Communication locale : application ↔ PostgreSQL, nginx ↔ application |
| Entrée/Sortie | État `ESTABLISHED,RELATED` | Réponses aux connexions autorisées (pare-feu à états, module `conntrack`) |
| Entrée | État `INVALID` → DROP | Paquets incohérents (scans, paquets forgés) |
| — | Tout le reste | **Journalisé** (5/min max, préfixes `IPT-DROP-IN` / `IPT-DROP-OUT`) puis **refusé** |

IPv6 n'étant pas utilisé, sa politique est également DROP (seule la boucle locale est autorisée).

Le piège des VM cloud : un pare-feu « tout en DROP » écrit pour un serveur physique bloque les services internes du fournisseur (DHCP, agent, DNS, métadonnées). La VM fonctionne quelques heures puis perd son réseau au renouvellement du bail DHCP. Nous avons donc identifié et autorisé explicitement ces services Azure.

#### Défense en profondeur
Deux pare-feu se superposent :
1. le **NSG Azure** (Network Security Group), devant la VM : seuls les ports 22, 80 et 443 y sont ouverts (80 ajouté à l'étape 3, 443 à l'étape 4) ;
2. **iptables** sur la VM, qui filtre aussi les flux sortants (le NSG ne s'en occupe pas par défaut).

Si l'un est mal configuré, l'autre protège encore la machine.

#### Méthode et précautions
- Outils installés **avant** de bloquer la sortie (`iptables-persistent` pour recharger les règles au démarrage) ;
- Règles écrites dans un fichier (`/etc/iptables/rules.v4`), chargées d'un bloc avec `iptables-restore` ;
- Application avec **`iptables-apply -t 120`** : les règles sont annulées automatiquement si l'administrateur ne confirme pas sous 120 s qu'une **nouvelle** connexion SSH fonctionne. Cela évite de perdre l'accès à la VM en cas d'erreur ;
- Redémarrage de fail2ban après le chargement, pour qu'il réinsère ses propres règles de bannissement.

#### Fichiers
- [`prod/iptables/rules.v4`](prod/iptables/rules.v4) → `/etc/iptables/rules.v4`
- [`prod/iptables/rules.v6`](prod/iptables/rules.v6) → `/etc/iptables/rules.v6`
- [`prod/setup-prod.sh`](prod/setup-prod.sh) : étape ajoutée au script de réinstallation

#### Tests de validation
| Test | Résultat attendu | Résultat |
|------|------------------|----------|
| Nouvelle connexion `ssh prod` pendant `iptables-apply` | Connexion | ✅ |
| `sudo apt update` (DNS Azure + HTTPS sortant) | Fonctionne | ✅ `All packages are up to date.` |
| `ping -c 2 1.1.1.1` | Répond | ✅ 0 % de perte |
| Connexion sortante vers `1.1.1.1:22` | Bloquée | ✅ `SORTIE 22 BLOQUEE` |
| Journaux noyau `IPT-DROP` | Paquets refusés tracés | ✅ (voir ci-dessous) |
| Redémarrage de la VM (`sudo reboot`) | Règles rechargées automatiquement | ✅ `policy DROP`, `netfilter-persistent` et `fail2ban` actifs |
| `nmap` depuis l'extérieur | Seul le 22 ouvert | ✅ 22 `open`, tout le reste `filtered` |

Les ports 80 et 443 apparaissent `filtered` dans nmap : ils sont autorisés par iptables, mais encore fermés dans le NSG Azure et aucun service n'écoute derrière. Ils seront ouverts à l'étape nginx.

![Scan nmap depuis l'extérieur](captures/11-iptables-nmap-externe.png)

<details>
<summary>Règles chargées (<code>iptables -L -n -v</code>) et sorties des tests</summary>

```
lucien@truitteur-prod:~$ sudo iptables -L -n -v --line-numbers | head -40
Chain INPUT (policy DROP 0 packets, 0 bytes)
num   pkts bytes target     prot opt in     out     source               destination
1        0     0 ACCEPT     0    --  lo     *       0.0.0.0/0            0.0.0.0/0
2      138 23308 ACCEPT     0    --  *      *       0.0.0.0/0            0.0.0.0/0            ctstate RELATED,ESTABLISHED
3        0     0 DROP       0    --  *      *       0.0.0.0/0            0.0.0.0/0            ctstate INVALID
4        0     0 ACCEPT     17   --  *      *       0.0.0.0/0            0.0.0.0/0            udp spt:67 dpt:68
5        0     0 ACCEPT     6    --  *      *       0.0.0.0/0            0.0.0.0/0            tcp dpt:22 ctstate NEW
6        0     0 ACCEPT     6    --  *      *       0.0.0.0/0            0.0.0.0/0            multiport dports 80,443 ctstate NEW
7        0     0 LOG_DROP_IN  0    --  *      *       0.0.0.0/0            0.0.0.0/0

Chain FORWARD (policy DROP 0 packets, 0 bytes)
num   pkts bytes target     prot opt in     out     source               destination

Chain OUTPUT (policy DROP 0 packets, 0 bytes)
num   pkts bytes target     prot opt in     out     source               destination
1        0     0 ACCEPT     0    --  *      lo      0.0.0.0/0            0.0.0.0/0
2      124 26929 ACCEPT     0    --  *      *       0.0.0.0/0            0.0.0.0/0            ctstate RELATED,ESTABLISHED
3        0     0 ACCEPT     17   --  *      *       0.0.0.0/0            0.0.0.0/0            udp spt:68 dpt:67
4       21  1260 ACCEPT     6    --  *      *       0.0.0.0/0            168.63.129.16        multiport dports 80,32526
5        0     0 ACCEPT     17   --  *      *       0.0.0.0/0            168.63.129.16        udp dpt:53
6        0     0 ACCEPT     6    --  *      *       0.0.0.0/0            168.63.129.16        tcp dpt:53
7        1    60 ACCEPT     6    --  *      *       0.0.0.0/0            169.254.169.254      tcp dpt:80
8        0     0 ACCEPT     6    --  *      *       0.0.0.0/0            0.0.0.0/0            multiport dports 80,443 ctstate NEW
9        0     0 ACCEPT     17   --  *      *       0.0.0.0/0            0.0.0.0/0            udp dpt:123
10       0     0 ACCEPT     1    --  *      *       0.0.0.0/0            0.0.0.0/0            icmptype 8
11       0     0 LOG_DROP_OUT  0    --  *      *       0.0.0.0/0            0.0.0.0/0

Chain LOG_DROP_IN (1 references)
num   pkts bytes target     prot opt in     out     source               destination
1        0     0 LOG        0    --  *      *       0.0.0.0/0            0.0.0.0/0            limit: avg 5/min burst 5 LOG flags 0 level 4 prefix "IPT-DROP-IN: "
2        0     0 DROP       0    --  *      *       0.0.0.0/0            0.0.0.0/0

Chain LOG_DROP_OUT (1 references)
num   pkts bytes target     prot opt in     out     source               destination
1        0     0 LOG        0    --  *      *       0.0.0.0/0            0.0.0.0/0            limit: avg 5/min burst 5 LOG flags 0 level 4 prefix "IPT-DROP-OUT: "
2        0     0 DROP       0    --  *      *       0.0.0.0/0            0.0.0.0/0

lucien@truitteur-prod:~$ sudo apt update 2>&1 | tail -2
Reading state information...
All packages are up to date.

lucien@truitteur-prod:~$ ping -c 2 1.1.1.1
64 bytes from 1.1.1.1: icmp_seq=1 ttl=54 time=3.85 ms
64 bytes from 1.1.1.1: icmp_seq=2 ttl=54 time=2.55 ms
2 packets transmitted, 2 received, 0% packet loss, time 1002ms

lucien@truitteur-prod:~$ timeout 5 bash -c 'echo > /dev/tcp/1.1.1.1/22' && echo "SORTIE 22 OUVERTE (anormal)" || echo "SORTIE 22 BLOQUEE (normal)"
SORTIE 22 BLOQUEE (normal)

lucien@truitteur-prod:~$ sudo journalctl -k --since "5 min ago" | grep IPT-DROP | tail -3
nov. 26 12:30:20 truitteur-prod kernel: IPT-DROP-OUT: IN= OUT=eth0 SRC=10.0.0.4 DST=1.1.1.1 LEN=60 ... PROTO=TCP SPT=47332 DPT=22 ... SYN
nov. 26 12:30:21 truitteur-prod kernel: IPT-DROP-OUT: IN= OUT=eth0 SRC=10.0.0.4 DST=1.1.1.1 LEN=60 ... PROTO=TCP SPT=47332 DPT=22 ... SYN
nov. 26 12:30:23 truitteur-prod kernel: IPT-DROP-OUT: IN= OUT=eth0 SRC=10.0.0.4 DST=1.1.1.1 LEN=60 ... PROTO=TCP SPT=47332 DPT=22 ... SYN
```
</details>

#### À compléter plus tard
- Étape livraison : autoriser la VM CI/CD (son IP uniquement) à se connecter au compte de déploiement ;
- ~~Étape HTTPS : ouvrir 443 dans le NSG Azure~~ fait à l'étape 4 ;
- PostgreSQL n'écoutera que sur `127.0.0.1` : le port 5432 n'est **pas** ouvert dans iptables.

#### Problème rencontré
Les avertissements `perl: warning: Setting locale failed` (client SSH qui transmet `LC_*=fr_FR.UTF-8`) ont été supprimés en installant le paquet `locales` et en générant la locale `fr_FR.UTF-8`.

### Étape 3 – Services du serveur de production (Java, PostgreSQL, nginx)

**Statut : services installés et testés. Le déploiement de l'application viendra avec la pipeline.**

#### Objectif
Le sujet demande sur la production : une JRE Java 17, un serveur PostgreSQL 15 et un nginx configuré en reverse proxy pour exposer l'application.

#### Architecture sur la VM
```
Internet ──► NSG Azure ──► iptables ──► nginx :80 ──► Spring Boot 127.0.0.1:8080 ──► PostgreSQL 127.0.0.1:5432
```
Seul nginx est joignable depuis l'extérieur. L'application et la base n'écoutent que sur l'interface locale : même si le pare-feu était mal configuré, elles resteraient inaccessibles depuis Internet.

#### Choix et justifications
| Élément | Choix | Pourquoi |
|---------|-------|----------|
| Java | `openjdk-17-jre-headless` (17.0.21) | Un **JRE** suffit pour exécuter l'application : le compilateur (JDK) reste sur la CI/CD. *Headless* : pas de bibliothèques graphiques. Moins de paquets = moins de failles |
| Base de données | `postgresql-15` (15.20), dépôts Debian officiels | Version exigée par le sujet, fournie directement par Debian 12 (correctifs de sécurité via Debian LTS) |
| Écoute PostgreSQL | `127.0.0.1` et `::1` uniquement (défaut Debian, vérifié) | La base n'est jamais exposée au réseau |
| Compte de base | Rôle `truitteur`, propriétaire de la base `truitteur` ; `REVOKE ALL ... FROM PUBLIC` | Moindre privilège : l'application n'utilise pas le super-utilisateur `postgres`, et aucun autre rôle n'a de droit sur la base |
| Mot de passe de la base | Généré aléatoirement (`openssl rand -base64 24`), jamais affiché ni versionné | Stocké dans `/etc/truitteur/truitteur.env` (`root:truitteur`, droits `640`) : lisible uniquement par root et l'application |
| Compte système | Utilisateur `truitteur`, shell `/usr/sbin/nologin` | L'application ne tournera pas en root ; ce compte ne permet aucune connexion interactive |
| Reverse proxy | nginx 1.22.1 | Seul point d'entrée web ; l'application n'est jamais exposée directement |

#### Durcissement de nginx
| Réglage | Effet |
|---------|-------|
| `server_tokens off` | L'en-tête `Server` n'indique plus la version de nginx (pas d'aide à la recherche de failles connues) |
| Site `default` supprimé | Aucune page par défaut exposée |
| `X-Content-Type-Options: nosniff` | Le navigateur n'essaie pas de deviner le type des fichiers (attaques par confusion de type MIME) |
| `X-Frame-Options: DENY` | Le site ne peut pas être affiché dans une iframe (*clickjacking*) |
| `Referrer-Policy: strict-origin-when-cross-origin` | Limite les informations transmises aux sites externes |
| `Permissions-Policy` | Désactive géolocalisation, caméra et micro |
| `location ~ /\.` → `deny all` | Bloque l'accès aux fichiers cachés (`.git`, `.env`…) |
| `location /actuator` → `deny all` | Bloque les endpoints techniques de Spring Boot, qui peuvent divulguer la configuration (OWASP A05 – mauvaise configuration de sécurité) |
| `client_max_body_size 5m` | Limite la taille des requêtes |
| En-têtes `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto` | L'application connaît l'IP réelle du client (journaux, limitation de débit) |
| Journaux dédiés | `/var/log/nginx/truitteur.access.log` et `truitteur.error.log` |

#### Fichiers
- [`prod/nginx/00-securite.conf`](prod/nginx/00-securite.conf) → `/etc/nginx/conf.d/00-securite.conf`
- [`prod/nginx/truitteur`](prod/nginx/truitteur) → `/etc/nginx/sites-available/truitteur` (lien dans `sites-enabled/`)
- [`prod/setup-prod.sh`](prod/setup-prod.sh) : installation, création du compte, de la base et du secret, configuration de nginx
- `/etc/truitteur/truitteur.env` : **non versionné** (contient le mot de passe de la base)

#### Tests de validation
| Test | Résultat attendu | Résultat |
|------|------------------|----------|
| `java -version` | OpenJDK 17 | ✅ 17.0.21.1 |
| `psql --version` | PostgreSQL 15 | ✅ 15.20 |
| `sudo nginx -v` | nginx installé | ✅ 1.22.1 |
| `ss -tlnp` : PostgreSQL | Local uniquement | ✅ `127.0.0.1:5432` et `[::1]:5432` |
| `ss -tlnp` : nginx | Port 80 | ✅ `0.0.0.0:80` |
| Connexion à la base avec le compte `truitteur` | OK | ✅ `current_user = truitteur` |
| `curl -sI http://127.0.0.1` | 502 (pas encore d'application), version masquée, en-têtes de sécurité | ✅ |

<details>
<summary>Sorties des tests</summary>

```
lucien@truitteur-prod:~$ java -version
openjdk version "17.0.21.1" 2026-11-17
OpenJDK Runtime Environment (build 17.0.21.1+2-1-deb12u1-Debian)
OpenJDK 64-Bit Server VM (build 17.0.21.1+2-1-deb12u1-Debian, mixed mode, sharing)
lucien@truitteur-prod:~$ psql --version
psql (PostgreSQL) 15.20 (Debian 15.20-0+deb12u1)

lucien@truitteur-prod:~$ sudo ss -tlnp | grep -E ':(80|5432|8080)\b'
LISTEN 0      244        127.0.0.1:5432      0.0.0.0:*    users:(("postgres",pid=3233,fd=6))
LISTEN 0      511          0.0.0.0:80        0.0.0.0:*    users:(("nginx",pid=3584,fd=5),("nginx",pid=3583,fd=5),("nginx",pid=1770,fd=5))
LISTEN 0      244            [::1]:5432         [::]:*    users:(("postgres",pid=3233,fd=5))

lucien@truitteur-prod:~$ sudo bash -c 'source /etc/truitteur/truitteur.env; PGPASSWORD=$SPRING_DATASOURCE_PASSWORD psql -h 127.0.0.1 -U truitteur -d truitteur -c "select current_user, version();"'
 current_user |                                                       version
--------------+---------------------------------------------------------------------------------------------------------------------
 truitteur    | PostgreSQL 15.20 (Debian 15.20-0+deb12u1) on x86_64-pc-linux-gnu, compiled by gcc (Debian 12.2.0-14+deb12u1) 12.2.0, 64-bit
(1 row)

lucien@truitteur-prod:~$ curl -sI http://127.0.0.1
HTTP/1.1 502 Bad Gateway
Server: nginx
Content-Type: text/html
Content-Length: 150
Connection: keep-alive
X-Content-Type-Options: nosniff
X-Frame-Options: DENY
Referrer-Policy: strict-origin-when-cross-origin
Permissions-Policy: geolocation=(), camera=(), microphone=()
```
</details>

Le **502 Bad Gateway** est attendu : nginx fonctionne et transmet bien les requêtes vers `127.0.0.1:8080`, mais l'application n'y est pas encore déployée.

#### Ouverture du port 80 dans le NSG Azure
Pour que le site soit joignable depuis Internet, une règle a été ajoutée au pare-feu Azure de la VM (`truitteur-prodNSG`) : **Allow-HTTP**, TCP 80, priorité 1010. Le formulaire Azure proposait par défaut le port **8080** avec le protocole **Any** : nous l'avons corrigé, car le 8080 est le port de l'application, qui ne doit jamais être exposé directement (tout passe par nginx). Le port 443 sera ouvert à l'étape HTTPS.

![Règle NSG Allow-HTTP](captures/12-nsg-regle-allow-http.png)

Test depuis l'extérieur : seuls les ports 22 et 80 sont ouverts ; HTTPS (pas encore configuré) et PostgreSQL restent filtrés. Le site répond (502 tant que l'application n'est pas déployée) sans divulguer la version de nginx.

![nmap et curl depuis l'extérieur](captures/13-nmap-curl-http-ouvert.png)

#### Problème rencontré
`nginx -v` renvoyait `command not found` alors que le paquet était installé : sur Debian, nginx est dans `/usr/sbin`, qui n'est pas dans le `PATH` des utilisateurs non privilégiés. Il faut utiliser `sudo nginx -v`.

### Étape 4 – HTTPS (serveur de production)

**Statut : validé, note A+ sur SSL Labs.**

#### Objectif
Chiffrer les échanges entre les utilisateurs et Truitteur : sans HTTPS, les mots de passe et les cookies de session circulent en clair et peuvent être interceptés (OWASP A02 – défaillances cryptographiques). Ce n'est pas demandé explicitement par le sujet, mais c'est indispensable pour une application web en production.

#### Nom de domaine
Un certificat est délivré pour un **nom**, pas pour une IP. Nous avons utilisé l'étiquette DNS gratuite d'Azure : **`truitteur.francecentral.cloudapp.azure.com`**, configurée sur l'IP publique de la VM (*VM → Vue d'ensemble → Nom DNS*). L'IP est en attribution **statique** : elle ne change pas au redémarrage.

![Étiquette DNS Azure et IP statique](captures/27-azure-nom-dns-ip-statique.png)

Nous avons écarté les domaines personnels d'un membre du groupe : ils pointent vers un site familial qui n'a rien à voir avec le projet. Les noms de certificats étant publiés dans des registres publics (*Certificate Transparency*), un sous-domaine aurait rendu ce site facile à retrouver.

#### Mise en place
1. **NSG Azure** : ajout de la règle `Allow-HTTPS` (TCP 443, priorité 1020). iptables autorisait déjà le 443 depuis l'étape 2.

![NSG avant l'ajout de la règle HTTPS](captures/28-nsg-avant-https.png)
![NSG avec la règle Allow-HTTPS](captures/29-nsg-allow-https.png)

2. **nginx** : `server_name _` remplacé par le nom du site, pour que certbot trouve le bon bloc `server` ;
3. **Certificat Let's Encrypt** avec certbot :
```bash
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d truitteur.francecentral.cloudapp.azure.com --redirect --agree-tos -m <mail> --no-eff-email
```
Let's Encrypt vérifie que nous contrôlons le nom (défi *HTTP-01* sur le port 80, déjà ouvert). certbot ajoute ensuite à nginx l'écoute sur le 443, le certificat et une redirection HTTP → HTTPS (`301`). Notre pare-feu autorisait déjà le 443 en sortie, nécessaire pour joindre Let's Encrypt.

4. **HSTS** (`Strict-Transport-Security: max-age=31536000`) : pendant 1 an, le navigateur refuse de se connecter au site autrement qu'en HTTPS, ce qui empêche les attaques par rétrogradation vers HTTP (*SSL stripping*).

#### Renouvellement automatique
Les certificats Let's Encrypt expirent au bout de **90 jours**. Le paquet certbot installe un minuteur systemd (`certbot.timer`) qui les renouvelle automatiquement avant l'échéance.

#### Fichiers
- [`prod/nginx/truitteur`](prod/nginx/truitteur) : configuration finale (après certbot), sur la VM dans `/etc/nginx/sites-available/truitteur`
- [`prod/nginx/truitteur-http.template`](prod/nginx/truitteur-http.template) : configuration initiale en HTTP, utilisée par le script avant certbot
- [`prod/setup-prod.sh`](prod/setup-prod.sh) : étape HTTPS ajoutée (`DOMAIN=<nom> sudo bash setup-prod.sh`)
- La clé privée du certificat reste sur la VM (`/etc/letsencrypt/`) et n'est **pas** versionnée.

#### Tests de validation
| Test | Résultat attendu | Résultat |
|------|------------------|----------|
| `curl -sI http://truitteur...` | Redirection vers HTTPS | ✅ `301 Moved Permanently` |
| `curl -sI https://truitteur...` | Certificat accepté, HSTS présent | ✅ `Strict-Transport-Security: max-age=31536000` (502 normal : application pas encore déployée) |
| `sudo certbot renew --dry-run` | Renouvellement simulé réussi | ✅ `all simulated renewals succeeded` |
| `systemctl list-timers \| grep certbot` | Minuteur programmé | ✅ `certbot.timer` actif |
| SSL Labs (Qualys) | Bonne note | ✅ **A+** : TLS 1.3, HSTS longue durée, politique CAA |

![Note A+ sur SSL Labs](captures/30-ssllabs-a-plus.png)

<details>
<summary>Sorties des tests</summary>

```
$ curl -sI http://truitteur.francecentral.cloudapp.azure.com | head -3
HTTP/1.1 301 Moved Permanently
Server: nginx

$ curl -sI https://truitteur.francecentral.cloudapp.azure.com | grep -iE 'HTTP/|strict'
HTTP/1.1 502 Bad Gateway
Referrer-Policy: strict-origin-when-cross-origin
Strict-Transport-Security: max-age=31536000

lucien@truitteur-prod:~$ sudo certbot renew --dry-run 2>&1 | tail -3
Congratulations, all simulated renewals succeeded:
  /etc/letsencrypt/live/truitteur.francecentral.cloudapp.azure.com/fullchain.pem (success)

lucien@truitteur-prod:~$ systemctl list-timers | grep certbot
Thu 2026-12-03 09:42:11 UTC 17h left      -      -      certbot.timer      certbot.service
```
</details>

#### Remarques
- SSL Labs signale l'absence d'échange de clés **post-quantique** (PQC). La version d'OpenSSL de Debian 12 ne propose pas encore ces algorithmes : c'est une piste d'amélioration, sans impact sur la note.
- Une requête HTTP qui n'utilise pas le nom du site (par exemple directement l'IP) reçoit maintenant une **404** : seul le nom officiel est servi.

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
Fichier : [`cicd/ssh/00-hardening.conf`](cicd/ssh/00-hardening.conf) → `/etc/ssh/sshd_config.d/00-hardening.conf`. Les réglages sont les mêmes que pour la prod (voir l'étape 1 plus haut pour le détail et la justification de chacun). Après `sudo sshd -t && sudo systemctl reload ssh`, j'ai gardé une session ouverte et testé depuis un deuxième terminal.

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
Fichiers : [`cicd/iptables/rules.v4`](cicd/iptables/rules.v4) et [`cicd/iptables/rules.v6`](cicd/iptables/rules.v6) → `/etc/iptables/`. Les règles reprennent celles de la prod (tout en `DROP` en entrée et en sortie, journalisation des paquets refusés, services internes Azure autorisés) avec trois différences :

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
Jenkins est lui-même écrit en Java, et sa doc dit qu'il faut **Java 21 ou plus** [6]. Au premier démarrage avec Java 17, il a refusé de se lancer (voir « Les problèmes que j'ai eus »).

Le sujet impose Java 17 pour **compiler Truitteur**, donc ça ne change pas. J'ai laissé les deux versions cohabiter :

| Java | À quoi il sert | Où |
|------|----------------|----|
| 17 (OpenJDK, Debian) | Compiler et tester Truitteur avec Maven | Java **par défaut** du système |
| 21 (Temurin) | Faire tourner Jenkins | Seulement pour le service Jenkins |

Debian 12 n'a pas Java 21 dans ses dépôts. J'ai donc ajouté le dépôt officiel d'Adoptium (Temurin) [7] et installé seulement le **JRE** (`temurin-21-jre`, 21.0.13.1), parce que Jenkins n'a pas besoin du compilateur.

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

J'ai enregistré le compte Let's Encrypt **sans e-mail**. J'ai appris que Let's Encrypt n'envoie plus d'alertes d'expiration [8]. Il faut donc surveiller le renouvellement nous-mêmes, avec `certbot renew --dry-run` et `systemctl list-timers`.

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
- **Jenkins ne démarre pas avec Java 17** : il exige Java 21 [6]. J'ai installé Temurin 21 à côté et ajouté une surcharge systemd (voir plus haut).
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
- **Java** : je garde Java 17 par défaut pour compiler Truitteur. SonarQube demande Java 21 [9].
- **PostgreSQL 15** [9] : j'ai créé un utilisateur `sonarqube` et une base du même nom (UTF8), puis j'ai donné à l'utilisateur un mot de passe aléatoire de 24 caractères, généré avec `openssl` et gardé dans un fichier en `umask 077`. Le mot de passe n'est jamais affiché ni publié.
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

**Premier échec.** Je pensais que le JRE 21 de Jenkins suffisait. Mais SonarQube s'arrête avec `Module jdk.jlink not found` : il lui faut le **JDK** 21 complet, et non le JRE, que j'avais déjà [9]. C'était mon erreur de ne pas avoir relu la documentation avant. J'ai installé `temurin-21-jdk` et changé `SONAR_JAVA_PATH` dans le service.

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
J'ai pris la version **3.99.0-15** (Linux x86-64) sur le site de Sonatype [10]. J'ai d'abord vérifié que le lien répond (`HTTP/2 200`), puis téléchargé l'archive (432 Mo) et comparé son empreinte **sha256** avec celle publiée par Sonatype : elles sont identiques, donc l'archive n'est ni corrompue ni modifiée.

![Lien valide](captures/94-nexus-lien-telechargement.png)
![Téléchargement](captures/96-nexus-telechargement.png)
![Empreinte publiée par Sonatype](captures/97-nexus-empreinte-sha256-fichier.png)
![Comparaison des deux empreintes](captures/98-nexus-empreinte-sha256-comparaison.png)

#### Utilisateur dédié et installation
Comme pour SonarQube, Nexus tourne avec un compte système `nexus` : sans dossier personnel et avec le shell `nologin`, personne ne peut s'y connecter. J'ai décompressé l'archive dans `/opt`, ce qui crée deux dossiers :
- `nexus-3.99.0-15` : le programme ;
- `sonatype-work` : les **données** de Nexus (dépôts, base interne, journaux). Il porte le nom de l'éditeur, **Sonatype**, qui n'a rien à voir avec SonarSource, l'éditeur de SonarQube. Programme et données sont séparés pour pouvoir mettre à jour l'un sans toucher l'autre.

Ensuite, `chown -R nexus:nexus` leur donne comme propriétaire l'utilisateur `nexus` [10].

![Utilisateur nexus](captures/95-nexus-utilisateur-systeme.png)
![Décompression dans /opt](captures/99-nexus-decompression-opt.png)
![Propriétaire des dossiers](captures/100-nexus-droits-opt.png)

#### Mémoire et Java
Le fichier `nexus.vmoptions` fixe la mémoire Java à environ 2,7 Go (`-Xms2703m -Xmx2703m`). J'ai gardé cette valeur par défaut, calculée pour ce genre de machine [11]. Autre point utile : l'archive contient **son propre JDK** (un Temurin 25 dans `/opt/nexus-3.99.0-15/jdk/`). Nexus ne dépend donc ni de Java 17 (celui du projet), ni de Java 21 (celui de Jenkins et SonarQube), et il n'y a rien à régler de ce côté.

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

## Sources

[1] Oracle, « Oracle Cloud Infrastructure Free Tier », *Oracle Cloud Infrastructure Documentation*. [En ligne]. Disponible : https://docs.oracle.com/iaas/Content/FreeTier/freetier.htm

[2] Debian, « Debian "bookworm" Release Information ». [En ligne]. Disponible : https://www.debian.org/releases/bookworm/

[3] Microsoft, « Azure for Students ». [En ligne]. Disponible : https://azure.microsoft.com/en-us/pricing/offers/ms-azr-0170p/

[4] Oracle, « Managing Account Upgrades and Payment Method », *Oracle Cloud Infrastructure Documentation*. [En ligne]. Disponible : https://docs.oracle.com/iaas/Content/Billing/Tasks/changingpaymentmethod.htm

[5] AzureSpeed, « Azure VM pricing in France Central ». [En ligne]. Disponible : https://www.azurespeed.com/AzureVmPricing/Regions/francecentral

[6] Jenkins, « Installing Jenkins : Linux ». [En ligne]. Disponible : https://www.jenkins.io/doc/book/installing/linux/

[7] Eclipse Adoptium, « Installing Eclipse Temurin on Linux ». [En ligne]. Disponible : https://adoptium.net/installation/linux/

[8] Let's Encrypt, « Expiration Notification Service Has Ended », 2025. [En ligne]. Disponible : https://letsencrypt.org/2025/06/26/expiration-notification-service-has-ended.html

[9] SonarSource, « SonarQube Community Build Documentation ». [En ligne]. Disponible : https://docs.sonarsource.com/sonarqube-community-build/

[10] Sonatype, « Installation Methods », *Sonatype Nexus Repository Documentation*. [En ligne]. Disponible : https://help.sonatype.com/repomanager3/installation/installation-methods

[11] Sonatype, « Sonatype Nexus Repository System Requirements ». [En ligne]. Disponible : https://help.sonatype.com/repomanager3/installation/system-requirements
