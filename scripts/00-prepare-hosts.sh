#!/bin/bash
# À exécuter en root sur nebula-ctl ET nebula-kvm
set -e
apt update && apt -y upgrade
apt install -y openssh-server rsync
systemctl enable --now ssh
grep -q nebula-ctl /etc/hosts || cat "$(dirname "$0")/../configs/hosts" >> /etc/hosts
getent hosts nebula-ctl nebula-kvm
