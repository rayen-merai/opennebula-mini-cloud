#!/bin/bash
# À exécuter en root sur nebula-ctl : installe le front-end OpenNebula avec miniONE
set -e
wget -O minione 'https://github.com/OpenNebula/minione/releases/latest/download/minione'
chmod +x minione
./minione --frontend --force   # --force : contourne la vérification d'espace disque
echo "Mot de passe oneadmin : /var/lib/one/.one/one_auth"
