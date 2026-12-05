# Private Mini-Cloud with OpenNebula

School project (ISI, Topic 3): a small **private IaaS cloud** built with **OpenNebula**. It can **create, isolate, monitor, snapshot, back up and restore** virtual machines from one web interface.

```mermaid
flowchart LR
    ADMIN["👤 Administrator<br/>web browser"]
    INTERNET(("🌍 Internet"))

    subgraph CTL["nebula-ctl · front-end · 192.168.236.131 · Ubuntu 24.04"]
        direction TB
        SUN["Sunstone / FireEdge<br/>web admin UI"]
        ONED["OpenNebula 7.4<br/>oned + scheduler"]
        DB[("MariaDB")]
        DSI[("Datastore default<br/>Alpine Linux 3.20 image")]
        DSB[("Datastore backups<br/>rsync")]
        SUN --> ONED
        ONED --> DB
        ONED --> DSI
    end

    subgraph KVM["nebula-kvm · KVM host · 192.168.236.130 · Ubuntu Server 26.04"]
        direction TB
        HV["KVM / QEMU / libvirt"]
        subgraph NET["private-isolated · br-iso · 10.10.10.0/24 · no physical NIC"]
            direction LR
            VM1["vm-web<br/>10.10.10.10"]
            VM2["vm-db<br/>10.10.10.11"]
            VM3["vm-3<br/>10.10.10.12"]
        end
        HV --> NET
    end

    ADMIN -- "HTTP :80" --> SUN
    ONED <-- "SSH · oneadmin · passwordless" --> HV
    DSI -. "VM disks copied" .-> HV
    HV -. "backups" .-> DSB
    NET -. "no route" .-x INTERNET

    classDef ctl fill:#EAF2FB,stroke:#1F4E79,color:#1F4E79
    classDef kvm fill:#EDF7EE,stroke:#2E7D32,color:#1B5E20
    classDef vm fill:#FFF3D6,stroke:#E69B00,color:#5A3A00
    classDef ext fill:#FDECEC,stroke:#B00020,color:#B00020
    class SUN,ONED,DB,DSI,DSB ctl
    class HV kvm
    class VM1,VM2,VM3 vm
    class INTERNET ext
    style CTL fill:#F5F9FE,stroke:#1F4E79,stroke-width:2px
    style KVM fill:#F4FBF4,stroke:#2E7D32,stroke-width:2px
    style NET fill:#FFFBF0,stroke:#E69B00,stroke-dasharray:5 5
```

---

## Table of contents

1. [Overview](#1-overview)
2. [Architecture](#2-architecture)
3. [Technical choices](#3-technical-choices)
4. [Repository layout](#4-repository-layout)
5. [Installation](#5-installation)
6. [Creating the cloud resources](#6-creating-the-cloud-resources)
7. [Verifying network isolation](#7-verifying-network-isolation)
8. [Monitoring](#8-monitoring)
9. [Snapshots](#9-snapshots)
10. [Backup and restore](#10-backup-and-restore)
11. [Operations guide (sysadmin)](#11-operations-guide-sysadmin)
12. [Demo scenario](#12-demo-scenario)
13. [Problems encountered and solutions](#13-problems-encountered-and-solutions)
14. [Possible improvements](#14-possible-improvements)

---

## 1. Overview

The goal is to reproduce, at a small scale, what a cloud provider offers: an administrator creates VMs on demand from ready-made templates, places them on an isolated network, watches their resource usage, and can roll them back (snapshots) or recover them (backups).

**Deliverables covered:**

| Requirement | Done |
|---|---|
| Working OpenNebula installation | ✅ OpenNebula 7.4 front-end on `nebula-ctl` |
| At least one operational virtualization host | ✅ KVM host `nebula-kvm` (state `on`) |
| 2–3 VMs created from templates | ✅ `vm-web`, `vm-db`, `vm-3` |
| At least one isolated virtual network | ✅ `private-isolated` (bridge `br-iso`) |
| Create / restore / delete a snapshot | ✅ VM snapshot and disk snapshot |
| Backup and restore a VM | ✅ rsync backup datastore, in-place restore |
| Operations procedure | ✅ [Section 11](#11-operations-guide-sysadmin) |

---

## 2. Architecture

The cloud runs on **two Ubuntu VMs in VMware Workstation**, on the same NAT network.

| Machine | Role | IP | OS |
|---|---|---|---|
| `nebula-ctl` | **Front-end (management node)**: `oned` daemon, scheduler, Sunstone web UI, MariaDB database, image and backup datastores | 192.168.236.131 | Ubuntu 24.04 |
| `nebula-kvm` | **Virtualization host**: runs the VMs with KVM / QEMU / libvirt | 192.168.236.130 | Ubuntu Server 26.04 |

- The two nodes talk over **passwordless SSH** as the `oneadmin` user, in both directions. The front-end deploys VMs this way, and the host pushes backups back to the front-end.
- The administrator uses **Sunstone** from a web browser at `http://192.168.236.131`, or the `one*` CLI tools on `nebula-ctl`.

### Logical components

| Component | Name | Details |
|---|---|---|
| Cluster | `default` (ID 0) | Groups the host, network and datastores |
| Host | `nebula-kvm` | Drivers: `kvm` (monitoring + virtualization) |
| Image | `Alpine Linux 3.20` | From the OpenNebula Marketplace, qcow2, 512 MB |
| Virtual network | `private-isolated` | Bridge `br-iso`, **no physical interface**, range 10.10.10.10–10.10.10.29 |
| Templates | `tpl-alpine-iso`, `tpl-alpine-2` | 0.1 CPU, 1 vCPU, 128 MB RAM, Alpine disk, NIC on the isolated network, VNC console |
| VMs | `vm-web`, `vm-db`, `vm-3` | Instantiated from the templates |
| Datastores | `default` (1), `system` (0), `backups` (100) | Images, running VM disks, backups (rsync) |

### Virtual machines

| VM | Template | IP |
|---|---|---|
| vm-web | tpl-alpine-iso | 10.10.10.10 |
| vm-db | tpl-alpine-iso | 10.10.10.11 |
| vm-3 | tpl-alpine-2 | 10.10.10.12 |

### Key concepts

- **Image**: the base disk (operating system) that each VM copies.
- **Template**: the "recipe" for a VM: CPU, RAM, which image, which network. Each instantiation creates a new VM.
- **Virtual network**: a virtual switch the VMs plug into. OpenNebula assigns IPs automatically from its address range.
- **Contextualization**: when a VM boots, OpenNebula injects its IP configuration and the admin's SSH key.
- **Snapshot**: a restore point kept *with* the VM. It is quick to take and revert, but is lost if the VM's disk is lost.
- **Backup**: a full copy of the VM stored on a *separate* datastore. It survives the loss of the VM.

---

## 3. Technical choices

| Choice | Reason |
|---|---|
| **OpenNebula 7.4** | Open source, lightweight, full-featured. It has a web UI and CLI, with native snapshots and backups. |
| **miniONE (`--frontend`)** | Installs and configures the whole front-end (packages, MariaDB, Sunstone, oneadmin password) in one command. |
| **Two-node architecture** | Separating management from compute matches the brief and mirrors a production setup. More hosts can be added without touching the front-end. |
| **KVM** | The native Linux hypervisor and the most common with OpenNebula. |
| **Alpine Linux** | Very small: 128 MB RAM is enough. The host PC has limited resources. |
| **Bridge with no physical interface** | `br-iso` is not attached to any NIC, so VMs can reach each other but have **no route to the outside**. This gives real isolation. |
| **rsync backup datastore** | Backup driver available in the Community Edition. Simple to set up, and stores backups on the front-end, away from the host. |

---

## 4. Repository layout

```
opennebula-mini-cloud/
├── README.md                        this documentation (diagram included)
├── configs/
│   ├── hosts                        /etc/hosts entries for both nodes
│   ├── iso.net                      isolated virtual network definition
│   ├── vm.tpl                       VM template definition
│   └── bk.ds                        backup datastore definition
└── scripts/
    ├── 00-prepare-hosts.sh          base packages + /etc/hosts (both nodes)
    ├── 01-install-frontend.sh       miniONE front-end install (nebula-ctl)
    ├── 02-install-kvm-node.sh       KVM node install (nebula-kvm)
    ├── 04-create-resources.sh       host, network, templates, VMs, backup datastore
    └── 05-demo-snapshot-backup.sh   snapshot and backup demo
```

---

## 5. Installation

### 5.1 Prerequisites

- Two Ubuntu VMs in VMware on the same network: `nebula-ctl` (≥ 2.5 GB RAM) and `nebula-kvm` (≥ 2 GB RAM).
- On `nebula-kvm`, enable **VM Settings → Processors → Virtualize Intel VT-x/EPT or AMD-V/RVI** (nested virtualization).
- On a Windows host, nested virtualization only works if Hyper-V / VBS are disabled (see [Section 13](#13-problems-encountered-and-solutions)).

### 5.2 Prepare both nodes

On **both** machines, as root:

```bash
sudo bash scripts/00-prepare-hosts.sh
```

This installs `openssh-server` and `rsync` and adds the entries from `configs/hosts`:

```
192.168.236.131  nebula-ctl
192.168.236.130  nebula-kvm
```

Check name resolution with `getent hosts nebula-ctl nebula-kvm`.

### 5.3 Install the front-end (`nebula-ctl`)

```bash
sudo bash scripts/01-install-frontend.sh
```

This runs `minione --frontend --force`. The `--force` flag skips the free-disk-space check, which is acceptable with small Alpine images. miniONE installs OpenNebula 7.4 with MariaDB, starts the services, and imports the Alpine Linux 3.20 image from the Marketplace.

- The `oneadmin` password is in `/var/lib/one/.one/one_auth`.
- Sunstone: `http://192.168.236.131`
- The "OpenNebula KS service FAILED" message at the end concerns an optional Kubernetes service and can be ignored.

### 5.4 Install the KVM node (`nebula-kvm`)

```bash
sudo bash scripts/02-install-kvm-node.sh
```

The script adds the OpenNebula repository **for the host's own Ubuntu version** (detected with `lsb_release`), installs `opennebula-node-kvm` and restarts `libvirtd`.

### 5.5 Passwordless SSH for `oneadmin`

On **nebula-ctl** (root):

```bash
cd /var/lib/one/.ssh && cat id_rsa.pub >> authorized_keys
su - oneadmin -c "ssh-keyscan nebula-ctl nebula-kvm >> ~/.ssh/known_hosts"
scp -r /var/lib/one/.ssh <user>@nebula-kvm:/tmp/onessh
```

On **nebula-kvm**:

```bash
sudo mkdir -p /var/lib/one/.ssh
sudo cp /tmp/onessh/* /var/lib/one/.ssh/
sudo chown -R oneadmin:oneadmin /var/lib/one/.ssh
sudo chmod 700 /var/lib/one/.ssh && sudo chmod 600 /var/lib/one/.ssh/id_rsa
```

Check that neither direction asks for a password:

```bash
su - oneadmin -c "ssh nebula-kvm hostname"     # on nebula-ctl
sudo -u oneadmin ssh nebula-ctl hostname       # on nebula-kvm
```

---

## 6. Creating the cloud resources

On **nebula-ctl**, as `oneadmin` (`sudo su - oneadmin`):

```bash
bash scripts/04-create-resources.sh
```

The script does the following, step by step:

```bash
onehost create nebula-kvm -i kvm -v kvm          # register the KVM host
onehost list                                     # wait for state "on"
onevnet create configs/iso.net                   # isolated network
onetemplate create configs/vm.tpl                # template
onetemplate clone tpl-alpine-iso tpl-alpine-2    # second template
onetemplate instantiate tpl-alpine-iso --name vm-web
onetemplate instantiate tpl-alpine-iso --name vm-db
onetemplate instantiate tpl-alpine-2   --name vm-3
onedatastore create configs/bk.ds                # backup datastore
```

### Isolated network: `configs/iso.net`

```
NAME            = "private-isolated"
VN_MAD          = "bridge"
BRIDGE          = "br-iso"
NETWORK_ADDRESS = "10.10.10.0"
NETWORK_MASK    = "255.255.255.0"
AR = [ TYPE = "IP4", IP = "10.10.10.10", SIZE = "20" ]
```

The same network can be created in **Sunstone → Networks → Virtual Networks → Create**:
- Driver **Bridged**
- Enable **"Use private host networking or a user-defined bridge"**
- Bridge `br-iso`
- Leave the physical device empty
- Address range: IPv4 starting at 10.10.10.10, size 20

### Template: `configs/vm.tpl`

```
NAME     = "tpl-alpine-iso"
CPU      = "0.1"
VCPU     = "1"
MEMORY   = "128"
DISK     = [ IMAGE = "Alpine Linux 3.20" ]
NIC      = [ NETWORK = "private-isolated" ]
GRAPHICS = [ TYPE = "VNC", LISTEN = "0.0.0.0" ]
CONTEXT  = [ NETWORK = "YES", SSH_PUBLIC_KEY = "$USER[SSH_PUBLIC_KEY]" ]
```

> **Tip:** to be able to log into the VNC console, add `PASSWORD = "<password>"` inside `CONTEXT` so the root password is set at boot.

### Backup datastore: `configs/bk.ds`

```
NAME       = "backups"
TYPE       = "BACKUP_DS"
DS_MAD     = "rsync"
TM_MAD     = "-"
RSYNC_HOST = "nebula-ctl"
RSYNC_USER = "oneadmin"
BASE_PATH  = "/var/lib/one/datastores/"
```

---

## 7. Verifying network isolation

From the VNC console of `vm-web` (Sunstone → VM → Console → VNC):

```bash
ping -c3 10.10.10.11    # vm-db     → replies     ✅ VMs can talk to each other
ping -c3 1.1.1.1        # Internet  → unreachable ✅ no access to the outside
```

---

## 8. Monitoring

- **Sunstone dashboard**: number of VMs, host CPU and memory usage.
- **Per-VM graphs**: *Real CPU* and *Real Memory* in each VM's Info tab.
- **CLI:**
  ```bash
  onehost show nebula-kvm    # host capacity and usage
  onevm show <vm>            # VM state, IP, disks, snapshots
  onevm top                  # live VM list
  ```

---

## 9. Snapshots

### VM snapshot (create, revert, delete)

```bash
onevm snapshot-create vm-web snap1      # create
# inside the VM: touch /root/TEST
onevm snapshot-revert vm-web 0          # revert → /root/TEST is gone
onevm snapshot-delete vm-web 0          # delete
```

### Disk snapshot (VM must be powered off)

```bash
onevm poweroff vm-db
onevm disk-snapshot-create vm-db 0 disk-snap1
onevm disk-snapshot-revert vm-db 0 0
onevm disk-snapshot-delete vm-db 0 0
onevm resume vm-db
```

Check with `onevm show <vm> | grep -A4 SNAPSHOT`, or in the VM's **Snapshot** / **Storage** tab in Sunstone.

---

## 10. Backup and restore

The VM is powered off before the backup so its disk is consistent.

**In Sunstone (as tested in this project):**

1. `vm-web` → **VM state → Power off**.
2. Backup tab → **Configure backups**: FS Freeze `NONE`, keep `3`, mode `FULL`.
3. **VM actions → Create Backup** → select the `backups` datastore → Finish.
4. The backup appears in the VM's **Backup** tab and in **Storage → Backups** (state *Ready*).
5. **Resume** the VM and create a file: `touch /root/AFTER_BACKUP`.
6. **Power off** → **VM actions → Restore Backup** → choose the backup.
7. **Resume**: `ls /root` shows that `AFTER_BACKUP` is gone, so the VM is back to its backed-up state.

**CLI equivalent:**

```bash
onevm poweroff vm-web
onevm backup vm-web -d 100                     # 100 = backups datastore ID
oneimage list                                  # BACKUP image, state rdy
# restore into a new VM:
oneimage restore <backup_image_id> --datastore 1
onetemplate instantiate <restored_template_id> --name vm-web-restored
```

---

## 11. Operations guide (sysadmin)

All commands run on **nebula-ctl** as **oneadmin** (`sudo su - oneadmin`). Every operation is also available in Sunstone.

### A. Check the cloud status

```bash
onehost list        # host must be "on"
onevm list          # VM states
onedatastore list   # datastores
```

### B. Create a VM

- **CLI:** `onetemplate instantiate tpl-alpine-iso --name <name>`
- **Sunstone:** Templates → VM Templates → select → Instantiate
- **Check:** `onevm list`. The state goes PENDING → PROLOG → BOOT → **RUNNING**.
- **Access:** Console → VNC, or SSH with the injected key.
- **If it fails** (FAILED / stuck in PENDING): read the error in `onevm show <vm>` and check the host is `on`.

### C. Manage templates

| Action | Command |
|---|---|
| List | `onetemplate list` |
| Create | `onetemplate create <file.tpl>` |
| Show | `onetemplate show <name>` |
| Edit | `onetemplate update <name>` |
| Clone | `onetemplate clone <source> <new>` |
| Delete | `onetemplate delete <name>` |

Editing a template only affects VMs created afterwards.

### D. Manage networks

| Action | Command |
|---|---|
| List | `onevnet list` |
| Details / leased IPs | `onevnet show <name>` |
| Create | `onevnet create <file.net>` |
| Add an address range | `onevnet addar <name> --ip <IP> --size <n>` |
| Delete | `onevnet delete <name>` (no VM may be using it) |

For an isolated network: `bridge` driver, no physical interface (empty PHYDEV).

### E. Snapshots

```bash
# VM snapshot
onevm snapshot-create <vm> <name>
onevm snapshot-revert <vm> <id>
onevm snapshot-delete <vm> <id>

# Disk snapshot (VM powered off)
onevm poweroff <vm>
onevm disk-snapshot-create <vm> <disk_id> <name>
onevm disk-snapshot-revert <vm> <disk_id> <snap_id>
onevm disk-snapshot-delete <vm> <disk_id> <snap_id>
onevm resume <vm>
```

### F. Backup

```bash
onevm poweroff <vm>
onevm backup <vm> -d <backup_datastore_id>
oneimage list       # BACKUP image in state rdy
```

**If the backup fails:** the host probably cannot reach the front-end over SSH. Test from nebula-kvm with `sudo -u oneadmin ssh nebula-ctl hostname`.

### G. Restore

- **Same VM:** power it off → **VM actions → Restore Backup** → pick the backup.
- **New VM:** `oneimage restore <backup_id> --datastore 1`, then `onetemplate instantiate <restored_template>`.
- **Check:** boot the VM and confirm the data matches the backup.

---

## 12. Demo scenario

1. **Cloud status:** Sunstone dashboard and `onehost list` (host `on`).
2. **Create a VM:** instantiate `tpl-alpine-iso` as `vm-demo` and watch it go to RUNNING with an IP from 10.10.10.0/24.
3. **Isolation:** from `vm-web`, `ping 10.10.10.11` works and `ping 1.1.1.1` fails.
4. **Snapshot:** take a snapshot, `touch /root/TEST`, revert, and the file is gone.
5. **Backup:** show the backup in **Storage → Backups**, then restore it and show `AFTER_BACKUP` is gone.

`scripts/05-demo-snapshot-backup.sh` runs the snapshot and backup steps from the CLI.

---

## 13. Problems encountered and solutions

| Problem | Cause | Solution |
|---|---|---|
| VMware: *"Virtualized Intel VT-x/EPT is not supported on this platform"* | Windows Hyper-V and Virtualization-Based Security (VBS) were holding VT-x | Turned off Memory Integrity, the Hyper-V features and VBS (registry), ran `bcdedit /set hypervisorlaunchtype off`, then rebooted |
| miniONE: *"Checking free disk space FAILED"* | Less free disk than recommended | `--force` flag, acceptable with lightweight Alpine images |
| miniONE: *"Checking ssh service is running FAILED"* | No SSH server on nebula-ctl | `apt install openssh-server && systemctl enable --now ssh` |
| *"Ensuring OpenNebula KS service is running FAILED"* | Optional Kubernetes service, not needed | Ignored; the core services work |
| `Unable to locate package opennebula-node-kvm` | Typo in the repository line (`open` instead of `opennebula`) | Fixed `sources.list` |
| Unmet dependencies (`libmysqlclient21`) | nebula-kvm runs Ubuntu 26.04 but the 24.04 repository was used | Used the OpenNebula 7.4 repository for Ubuntu 26.04 |
| SSH nebula-kvm → nebula-ctl: *"Connection refused"* | Old, wrong IP for nebula-ctl in `/etc/hosts` | Fixed `/etc/hosts` on both nodes |
| `onevnet create`: *"No VN_MAD in template"* | Definition file not saved correctly | Created the network in Sunstone |
| Could not log into the VM console | No root password set in the template; AZERTY keyboard vs VNC QWERTY | Temporary SSH access with the key injected by contextualization: a temporary IP on `br-iso` (`ip addr add 10.10.10.1/24 dev br-iso`), then `passwd`, then the temporary IP removed |
| Forgotten password on nebula-kvm | — | Reset through GRUB recovery mode |
| Limited RAM on the host PC | — | 128 MB Alpine VMs, desktop GUI disabled on the front-end, extra desktop VM powered off |

---

## 14. Possible improvements

- Add more KVM hosts for high availability and live migration.
- Use 802.1Q VLANs or VXLAN to isolate several tenant networks.
- Schedule automatic backups (Backup Jobs / Scheduled Actions) to an external backup server.
- Add security groups (per-VM firewall rules).
- Monitor with Prometheus and Grafana.
- Manage users, groups and quotas for multi-tenant use.

---

## Technologies

OpenNebula 7.4 · miniONE · KVM / QEMU / libvirt · VMware Workstation · Ubuntu 24.04 / 26.04 · Alpine Linux 3.20 · MariaDB · rsync
