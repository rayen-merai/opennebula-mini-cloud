# Mini-cloud privé avec OpenNebula

Projet ISI — **Sujet 3** : mise en place d'un mini-cloud privé avec OpenNebula permettant de **créer, isoler, superviser, sauvegarder et restaurer** des machines virtuelles.

![Architecture](images/architecture.png)

## Architecture

| Machine | Rôle | IP | OS |
|---|---|---|---|
| `nebula-ctl` | Front-end OpenNebula 7.4 (oned, scheduler, Sunstone, MariaDB, datastores) | 192.168.236.131 | Ubuntu 24.04 |
| `nebula-kvm` | Hôte de virtualisation KVM | 192.168.236.130 | Ubuntu Server 26.04 |

Machines virtuelles (Alpine Linux 3.20, 128 Mo RAM) sur le réseau isolé `private-isolated` (bridge `br-iso`, 10.10.10.0/24, sans interface physique) :

| VM | Template | IP |
|---|---|---|
| vm-web | tpl-alpine-iso | 10.10.10.10 |
| vm-db | tpl-alpine-iso | 10.10.10.11 |
| vm-3 | tpl-alpine-2 | 10.10.10.12 |

## Contenu du dépôt

```
configs/   définitions OpenNebula (réseau isolé, template, datastore de sauvegarde, /etc/hosts)
scripts/   scripts d'installation et de démonstration
docs/      rapport du projet et procédure d'exploitation
images/    schéma d'architecture
```

## Installation rapide

1. **Les deux machines** : `sudo bash scripts/00-prepare-hosts.sh`
2. **nebula-ctl** : `sudo bash scripts/01-install-frontend.sh`
3. **nebula-kvm** : `sudo bash scripts/02-install-kvm-node.sh`
4. **Clés SSH oneadmin** : suivre `scripts/03-ssh-keys.md`
5. **nebula-ctl (oneadmin)** : `bash scripts/04-create-resources.sh`

## Fonctionnalités démontrées

- Création de VMs à partir de templates
- Réseau virtuel isolé (communication entre VMs uniquement)
- Supervision (Sunstone, `onehost`, `onevm`)
- Snapshots de VM et de disque (création, restauration, suppression)
- Sauvegarde et restauration d'une VM (datastore rsync)

Voir [docs/procedure-exploitation.md](docs/procedure-exploitation.md) pour les commandes d'administration.

## Technologies

OpenNebula 7.4 · miniONE · KVM / libvirt · VMware Workstation · Ubuntu · Alpine Linux · MariaDB
