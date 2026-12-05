# Template de VM légère Alpine sur le réseau isolé
NAME     = "tpl-alpine-iso"
CPU      = "0.1"
VCPU     = "1"
MEMORY   = "128"
DISK     = [ IMAGE = "Alpine Linux 3.20" ]
NIC      = [ NETWORK = "private-isolated" ]
GRAPHICS = [ TYPE = "VNC", LISTEN = "0.0.0.0" ]
CONTEXT  = [
  NETWORK        = "YES",
  SSH_PUBLIC_KEY = "$USER[SSH_PUBLIC_KEY]"
]
