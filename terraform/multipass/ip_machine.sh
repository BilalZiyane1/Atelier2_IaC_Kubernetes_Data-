#!/usr/bin/env bash
# Renvoie l'adresse IP d'une machine Multipass, au format JSON attendu par Terraform.
# La colonne "IPv4" est repérée par son nom, car sa position change selon les versions.
set -euo pipefail

nom="${1:?Usage: ip_machine.sh INSTANCE_NAME}"
ip=$(multipass list --format csv | awk -F, -v nom="$nom" '
  NR == 1   { for (i = 1; i <= NF; i++) if ($i == "IPv4") col = i }
  $1 == nom { ip = $col }
  END       { print ip }')

if [[ -z "$ip" ]]; then
  printf "No IPv4 address found for Multipass instance '%s'; make sure it is running.\n" "$nom" >&2
  exit 1
fi

printf '{"ip": "%s"}\n' "$ip"