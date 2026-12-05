#!/bin/bash
# À exécuter sur nebula-ctl en tant que oneadmin : crée hôte, réseau, templates, VMs et datastore de sauvegarde
set -e
C="$(dirname "$0")/../configs"
onehost create nebula-kvm -i kvm -v kvm
echo "Attente de l'hôte..."; sleep 60; onehost list
onevnet create "$C/iso.net"
onetemplate create "$C/vm.tpl"
onetemplate clone tpl-alpine-iso tpl-alpine-2
onetemplate instantiate tpl-alpine-iso --name vm-web
onetemplate instantiate tpl-alpine-iso --name vm-db
onetemplate instantiate tpl-alpine-2   --name vm-3
onedatastore create "$C/bk.ds"
onevm list
