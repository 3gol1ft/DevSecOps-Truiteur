#!/usr/bin/env bash
# Création de la VM de production (à lancer dans Azure Cloud Shell)
set -e

az group create -n rg-truitteur-francecentral -l francecentral

az vm create -g rg-truitteur-francecentral -n truitteur-prod -l francecentral \
  --image Debian:debian-12:12-gen2:latest --size Standard_D2as_v7 \
  --priority Spot --eviction-policy Deallocate --max-price -1 \
  --admin-username lucien \
  --ssh-key-values 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM5ouWd7FYS9/iMDACPU47/CCxhwVInLbjtQYjpXlP3L lucien-truitteur' \
  --os-disk-size-gb 64 --storage-sku StandardSSD_LRS --nsg-rule SSH

# Arrêt automatique à 23 h (heure de Paris)
az vm auto-shutdown -g rg-truitteur-francecentral -n truitteur-prod --time 2200
