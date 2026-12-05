#!/bin/bash
# Démonstration (oneadmin sur nebula-ctl) : snapshots et sauvegarde/restauration
# Usage : bash 05-demo-snapshot-backup.sh <ID_datastore_backups>
set -e
BK_DS=${1:-100}
wait_state() { until onevm show "$1" | grep -q "LCM_STATE *: *$2\|^STATE *: *$2"; do sleep 3; done; }

echo "== Snapshot de VM =="
onevm snapshot-create vm-web snap1; sleep 10
onevm show vm-web | grep -A3 SNAPSHOT || true
onevm snapshot-revert vm-web 0; sleep 10
onevm snapshot-delete vm-web 0

echo "== Snapshot de disque =="
onevm poweroff vm-db; wait_state vm-db POWEROFF
onevm disk-snapshot-create vm-db 0 disk-snap1; sleep 10
onevm disk-snapshot-revert vm-db 0 0; sleep 10
onevm disk-snapshot-delete vm-db 0 0; sleep 5
onevm resume vm-db

echo "== Sauvegarde =="
onevm poweroff vm-web; wait_state vm-web POWEROFF
onevm backup vm-web -d "$BK_DS"
oneimage list
