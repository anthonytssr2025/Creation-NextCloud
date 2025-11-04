#!/bin/bash
set -euo pipefail

# set -e  arrête le script dès qu'une commande échoue
# set -u  provoque une erreur si on tente d'utiliser une variable non définie
# set -o  pipefail si une commande dans un pipe échoue, le script échoue aussi
# (ces options rendent le script plus robuste et évitent des erreurs silencieuses)

# ============================================================
# Ces lignes sont juste des rappels pour l'utilisateur :
# 1. sudo nano install-nextcloud-cli.sh      créer/éditer le fichier
# 2. sudo chmod +x install-nextcloud-cli.sh  rendre le script exécutable
# 3. sudo ./install-nextcloud-cli.sh         lancer le script
# ============================================================

# === Variables de configuration ===
INTERFACE="ens33"                     # Nom de l'interface réseau (à adapter selon la machine)
STATIC_IP="192.168.10.47"             # IP fixe à attribuer au serveur Debian
GATEWAY="192.168.10.1"                # Passerelle (généralement l'adresse du routeur)
DNS="192.168.10.43 8.8.8.8"           # Serveurs DNS (ici mon windows Serveur et Google)  

# === Variables Nextcloud et base de données ===
NEXTCLOUD_DIR="/var/www/nextcloud"    # Répertoire d'installation de Nextcloud
DB_NAME="nextcloud"                   # Nom de la base de données  
DB_USER="nextclouduser"               # Nom de l'utilisateur MySQL/MariaDB
DB_PASS="Password"                    # Mot de passe de cet utilisateur 
ADMIN_USER="admin"                    # Identifiant de l'administrateur Nextcloud  
ADMIN_PASS="Password"                 # Mot de passe de l'administrateur  
SERVER_IP="${STATIC_IP}"              # L'adresse IP du serveur (réutilisée plus bas)  

# === Étape 1 : Configuration IP statique ===
echo "=== [1/13] Configuration IP statique ==="
# Sauvegarde du fichier /etc/network/interfaces avec un horodatage
sudo cp /etc/network/interfaces /etc/network/interfaces.bak.$(date +%F_%T) || true

# Écriture d'une nouvelle configuration réseau statique (tee sert à écrire un text dans le document, EOF = D'ici à ici)
cat <<EOF | sudo tee /etc/network/interfaces >/dev/null
# Configuration réseau statique générée automatiquement
auto lo
iface lo inet loopback

auto ${INTERFACE}
iface ${INTERFACE} inet static
    address ${STATIC_IP}
    netmask 255.255.255.0
    gateway ${GATEWAY}
    dns-nameservers ${DNS}
EOF

# Redémarrage du service réseau pour appliquer la configuration
echo "Redémarrage du service réseau..."
sudo systemctl restart networking || (sudo ifdown ${INTERFACE} && sudo ifup ${INTERFACE})

# === Étape 2 : Vérification de la connectivité Internet ===
echo "=== [2/13] Vérification connectivité ==="
#Si le ping passe écrit : sinon : 
if ping -c 2 8.8.8.8 >/dev/null 2>&1; then
  echo "Connectivité Internet OK."
else
  echo "⚠️ Pas d'accès Internet détecté — vérifier la config réseau."
fi

# === Étape 3 : Mise à jour du système ===
echo "=== [3/13] Mise à jour système ==="
sudo apt update && sudo apt upgrade -y

# === Étape 4 : Installation des paquets nécessaires ===
echo "=== [4/13] Installation paquets requis ==="
# Ici on installe : 
# Apache2 (serveur web) // PHP et ses modules nécessaires à Nextcloud // MariaDB (base de données) // ssl-cert pour les certificats auto-signés // net-tools pour ifconfig, etc.
sudo apt install -y apache2 libapache2-mod-php php php-cli php-gd php-mbstring php-curl php-xml php-zip php-intl php-bcmath php-gmp php-mysql php-ldap unzip wget mariadb-server ssl-cert net-tools

# === Étape 5 : Activation des modules Apache ===
echo "=== [5/13] Activation modules Apache ==="
# a2enmod est un utilitaire Debian/Ubuntu servant à activer des modules Apache.
# - rewrite : pour les redirections .htaccess // headers/env/dir/mime : gestion des fichiers, types MIME, en-têtes HTTP // ssl : pour HTTPS
sudo a2enmod rewrite headers env dir mime ssl
sudo systemctl enable --now apache2

# === Étape 6 : Activation et démarrage de MariaDB ===
echo "=== [6/13] MariaDB ==="
sudo systemctl enable --now mariadb

# === Étape 7 : Configuration de la base de données ===
echo "=== [7/13] Config DB ==="
# Suppression de l’ancienne base/utilisateur s’ils existent
sudo mysql -e "DROP DATABASE IF EXISTS \`${DB_NAME}\`;"
sudo mysql -e "DROP USER IF EXISTS '${DB_USER}'@'localhost';"
# Création de la nouvelle base et de l’utilisateur
sudo mysql -e "CREATE DATABASE \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;"
sudo mysql -e "CREATE USER '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';"
sudo mysql -e "GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'localhost';"
sudo mysql -e "FLUSH PRIVILEGES;"

# === Étape 8 : Téléchargement et préparation de Nextcloud ===
echo "=== [8/13] Téléchargement Nextcloud ==="
sudo systemctl stop apache2 || true
sudo rm -rf "${NEXTCLOUD_DIR}"                                              # Suppression de toute ancienne installation
cd /var/www
sudo wget --progress=bar:force https://download.nextcloud.com/server/releases/latest.zip     # Téléchargement avec progress-bar pour voir l'avancement
sudo unzip -q latest.zip
sudo chown -R www-data:www-data nextcloud                                   # Droits pour Apache
sudo chmod -R 755 nextcloud
sudo mkdir -p "${NEXTCLOUD_DIR}/data"                                       # Dossier des fichiers utilisateurs
sudo chown -R www-data:www-data "${NEXTCLOUD_DIR}"

# === Étape 9 : Création du VirtualHost Apache ===
# EOF pour savoir de ou à ou et tee pour écrire dans : 
cat <<EOF | sudo tee /etc/apache2/sites-available/nextcloud.conf >/dev/null
<VirtualHost *:80>
    ServerAdmin admin@nextcloud.local
    DocumentRoot ${NEXTCLOUD_DIR}
    ServerName ${SERVER_IP}

    <Directory ${NEXTCLOUD_DIR}/>
        Options +FollowSymlinks
        AllowOverride All
        Require all granted
        <IfModule mod_dav.c>
            Dav off
        </IfModule>
    </Directory>  
</VirtualHost>

<VirtualHost *:443>
    ServerAdmin admin@nextcloud.local
    DocumentRoot ${NEXTCLOUD_DIR}
    ServerName ${SERVER_IP}
    SSLEngine on
    SSLCertificateFile /etc/ssl/certs/ssl-cert-snakeoil.pem
    SSLCertificateKeyFile /etc/ssl/private/ssl-cert-snakeoil.key

    <Directory ${NEXTCLOUD_DIR}/>
        Options +FollowSymlinks
        AllowOverride All
        Require all granted
        <IfModule mod_dav.c>
            Dav off
        </IfModule>
    </Directory>
</VirtualHost>
EOF
# Ajout du ServerName global pour éviter le message d'avertissement Apache
if ! grep -q "ServerName ${SERVER_IP}" /etc/apache2/apache2.conf; then
  echo "ServerName ${SERVER_IP}" | sudo tee -a /etc/apache2/apache2.conf >/dev/null
fi

# === Étape 10 : Activation du site Nextcloud ===
echo "=== [10/13] Activation site Nextcloud ==="
# Activation du VirtualHost Nextcloud
sudo a2ensite nextcloud.conf
# Désactivation du site par défaut
sudo a2dissite 000-default.conf || true
# Vérification rapide de la configuration Apache
sudo apache2ctl configtest
# Redémarrage du service Apache pour appliquer la configuration
sudo systemctl restart apache2

# === Étape 11 : Installation de Nextcloud via la commande OCC ===
echo "=== [11/13] Installation Nextcloud via OCC (sautée si config Apache KO) ==="
sudo -u www-data php ${NEXTCLOUD_DIR}/occ maintenance:install \
  --database "mysql" --database-name "${DB_NAME}" \
  --database-user "${DB_USER}" --database-pass "${DB_PASS}" \
  --admin-user "${ADMIN_USER}" --admin-pass "${ADMIN_PASS}"

# === Étape 12 : Configuration du domaine de confiance ===
echo "=== [12/13] trusted_domains ==="
sudo -u www-data php ${NEXTCLOUD_DIR}/occ config:system:set trusted_domains 0 --value="${SERVER_IP}"

# === Étape 13 : Permissions finales et redémarrage ===
echo "=== [13/13] Permissions finales et restart ==="
# chown : change le propriétaire d’un fichier ou dossier.
# -R : applique récursivement à tout le contenu du répertoire.
# www-data:www-data : utilisateur et groupe du service Apache sur Debian/Ubuntu.
sudo chown -R www-data:www-data "${NEXTCLOUD_DIR}"
sudo chmod -R 750 "${NEXTCLOUD_DIR}"
sudo systemctl restart apache2

# === Fin de l'installation ===
echo "=== INSTALLATION (fin) ==="
echo "Nextcloud (s'il a été installé) disponible sur: https://${SERVER_IP}/"
echo "Admin: ${ADMIN_USER} / ${ADMIN_PASS}"