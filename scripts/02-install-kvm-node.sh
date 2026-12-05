#!/bin/bash
# À exécuter en root sur nebula-kvm : installe le nœud KVM OpenNebula
set -e
UBUNTU_VERSION=$(lsb_release -rs)          # ex. 26.04
apt -y install gnupg wget
mkdir -p /etc/apt/keyrings
wget -q -O- https://downloads.opennebula.io/repo/repo2.key | gpg --dearmor --yes -o /etc/apt/keyrings/opennebula.gpg
echo "deb [signed-by=/etc/apt/keyrings/opennebula.gpg] https://downloads.opennebula.io/repo/7.4/Ubuntu/${UBUNTU_VERSION} stable opennebula" \
  > /etc/apt/sources.list.d/opennebula.list
apt update && apt -y install opennebula-node-kvm
systemctl restart libvirtd
kvm-ok || echo "Attention : pas d'accélération KVM (émulation QEMU)"
