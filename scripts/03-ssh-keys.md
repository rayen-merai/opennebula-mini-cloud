# Clés SSH de l'utilisateur oneadmin

OpenNebula a besoin d'un SSH **sans mot de passe** entre le front-end et l'hôte, dans les deux sens.

## Sur nebula-ctl (root)
```bash
cd /var/lib/one/.ssh && cat id_rsa.pub >> authorized_keys
su - oneadmin -c "ssh-keyscan nebula-ctl nebula-kvm >> ~/.ssh/known_hosts"
scp -r /var/lib/one/.ssh <utilisateur>@nebula-kvm:/tmp/onessh
```

## Sur nebula-kvm
```bash
sudo mkdir -p /var/lib/one/.ssh
sudo cp /tmp/onessh/* /var/lib/one/.ssh/
sudo chown -R oneadmin:oneadmin /var/lib/one/.ssh
sudo chmod 700 /var/lib/one/.ssh && sudo chmod 600 /var/lib/one/.ssh/id_rsa
```

## Vérification (aucun mot de passe ne doit être demandé)
```bash
su - oneadmin -c "ssh nebula-kvm hostname"     # sur nebula-ctl
sudo -u oneadmin ssh nebula-ctl hostname       # sur nebula-kvm
```
