
# 📘 Script d’installation automatisée Nextcloud (Debian 12)

## 🎯 Objectif
Automatiser l’installation complète de **Nextcloud** sur un serveur Debian/Ubuntu.  
Le script configure automatiquement :
- Interface réseau avec **IP statique**  
- **Serveur web Apache**  
- **PHP** avec tous les modules requis  
- **MariaDB** et la base de données Nextcloud  
- Nextcloud avec droits, VirtualHost Apache et domaine de confiance  

## ⚙️ Fonctionnement général
Le script utilise `set -euo pipefail` pour interrompre l’exécution en cas d’erreur, garantissant ainsi une installation fiable.

### Étapes principales
1. **Configuration réseau**
   - Sauvegarde du fichier `/etc/network/interfaces`  
   - Configuration de l’interface, IP, passerelle et DNS  
   - Redémarrage du service réseau  
   - Vérification de la connectivité Internet (`ping 8.8.8.8`)  

2. **Mise à jour du système**
```bash
apt update && apt upgrade -y
```

3. **Installation des paquets nécessaires**
- Apache2, PHP et modules requis  
- MariaDB  
- ssl-cert (certificat auto-signé)  
- net-tools  
- Activation des modules Apache : `rewrite`, `headers`, `env`, `dir`, `mime`, `ssl`  
- Activation et démarrage automatique d’Apache et MariaDB  

4. **Configuration de la base de données**
- Suppression éventuelle des anciennes bases et utilisateurs  
- Création d’une nouvelle base et d’un utilisateur dédié avec droits complets  

5. **Installation et configuration de Nextcloud**
- Téléchargement de la dernière version de Nextcloud  
- Extraction dans `/var/www/nextcloud`  
- Attribution des droits corrects (`www-data`)  
- Création du VirtualHost Apache avec HTTP/HTTPS (certificat auto-signé)  
- Ajout du `ServerName` global pour éviter les avertissements Apache  
- Activation du site Nextcloud et désactivation du site par défaut  
- Vérification de la configuration Apache (`apache2ctl configtest`) et redémarrage automatique  

6. **Installation via OCC (CLI)**
- Création du compte administrateur et configuration de la base de données  
- Définition du domaine de confiance (`trusted_domains`)  
- Attribution finale des permissions et redémarrage d’Apache  

## 🔧 Variables principales à personnaliser

| Variable       | Description                   | Exemple                     |
|----------------|-------------------------------|-----------------------------|
| INTERFACE      | Interface réseau à configurer | ens33                       |
| STATIC_IP      | IP fixe du serveur            | 192.168.10.47              |
| GATEWAY        | Passerelle réseau             | 192.168.10.1               |
| DNS            | Serveurs DNS                  | "192.168.10.43 8.8.8.8"   |
| DB_NAME        | Nom de la base Nextcloud      | nextcloud                   |
| DB_USER        | Utilisateur DB Nextcloud      | nextclouduser               |
| DB_PASS        | Mot de passe DB               | motdepasse                  |
| ADMIN_USER     | Compte administrateur Nextcloud | admin                     |
| ADMIN_PASS     | Mot de passe admin            | motdepasse                  |

## 🚀 Exécution

```bash
sudo nano install-nextcloud-cli.sh      # Créer ou modifier le script
sudo chmod +x install-nextcloud-cli.sh  # Rendre le script exécutable
sudo ./install-nextcloud-cli.sh         # Lancer l’installation
```

## 🌐 Accès après installation
- URL Web : `https://<STATIC_IP>/`  
- Identifiant : défini dans `ADMIN_USER`  
- Mot de passe : défini dans `ADMIN_PASS`  

## 📝 Remarques
- Script conçu pour une **installation complète et sécurisée**.  
- Apache est redémarré automatiquement après configuration.  
- Adapté pour un **environnement pédagogique ou serveur local TSSR**.