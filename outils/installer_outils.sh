#!/usr/bin/env bash
# Vérifie les outils de l'atelier, installe ceux qui manquent et affiche leurs versions.
# Systèmes pris en charge : macOS (Homebrew), Ubuntu, Fedora et Windows avec WSL (Ubuntu).
set -euo pipefail
KUBECTL_VERSION=v1.36.8
HELM_VERSION=v4.3.3
KIND_VERSION=v0.31.0
 
# 1. Détecter le système et le processeur
case "$(uname -s)" in
  Darwin) OS=macos; DISTRO=macos; PLATEFORME=darwin ;;
  Linux)
    PLATEFORME=linux
    if grep -qi microsoft /proc/version; then OS=wsl; else OS=linux; fi
    . /etc/os-release
    DISTRO="${ID:-unknown}"
    ;;
  *) echo "Système d'exploitation non pris en charge : $(uname -s)"; exit 1 ;;
esac
case "$(uname -m)" in x86_64) ARCH=amd64 ;; *) ARCH=arm64 ;; esac
BIN=/usr/local/bin; SUDO=""; [ -w "$BIN" ] || SUDO=sudo

# 3. Installer un outil manquant
installer() {
  echo ">> Installation de $1"
  if [ "$1" = multipass ] && [ "$OS" = wsl ]; then
    echo "Installez Multipass pour Windows depuis https://canonical.com/multipass, puis relancez."
    exit 1
  fi
  case "$1-$DISTRO" in
    terraform-macos) brew install hashicorp/tap/terraform ;;
    terraform-ubuntu) codename=$(. /etc/os-release; echo "${VERSION_CODENAME:-${UBUNTU_CODENAME:-}}")
                      [ -n "$codename" ] || { echo "Impossible de déterminer la version Ubuntu."; exit 1; }
                      sudo install -d -m 0755 /usr/share/keyrings
                      curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor --yes -o /usr/share/keyrings/hashicorp.gpg
                      echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $codename main" \
                        | sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null
                      sudo apt-get update -q && sudo apt-get install -y terraform ;;
    terraform-fedora) curl -fsSL https://rpm.releases.hashicorp.com/fedora/hashicorp.repo \
                        | sudo tee /etc/yum.repos.d/hashicorp.repo >/dev/null
                      sudo dnf install -y terraform ;;
    terraform-*)     echo "Terraform : distribution non prise en charge ($DISTRO)."; exit 1 ;;
    ansible-macos)   brew install ansible ;;
    ansible-ubuntu)  sudo apt-get update -q && sudo apt-get install -y ansible-core ;;
    ansible-fedora)  sudo dnf install -y ansible-core ;;
    ansible-*)       echo "Ansible : distribution non prise en charge ($DISTRO)."; exit 1 ;;
    multipass-macos) brew install --cask multipass ;;
    multipass-ubuntu)
                     if ! command -v snap >/dev/null; then
                       sudo apt-get update -q && sudo apt-get install -y snapd
                     fi
                     sudo snap install multipass ;;
    multipass-fedora)
                     if ! command -v snap >/dev/null; then sudo dnf install -y snapd; fi
                     sudo systemctl enable --now snapd.socket
                     if [ ! -e /snap ] && [ ! -L /snap ]; then sudo ln -s /var/lib/snapd/snap /snap; fi
                     sudo snap wait system seed.loaded
                     sudo snap install multipass ;;
    multipass-*)    echo "Multipass : distribution non prise en charge ($DISTRO)."; exit 1 ;;
    kubectl-*)       curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/$KUBECTL_VERSION/bin/$PLATEFORME/$ARCH/kubectl"
                     $SUDO install -m 0755 /tmp/kubectl "$BIN/kubectl" ;;
    helm-*)          curl -fsSL "https://get.helm.sh/helm-$HELM_VERSION-$PLATEFORME-$ARCH.tar.gz" | tar -xz -C /tmp
                     $SUDO install -m 0755 "/tmp/$PLATEFORME-$ARCH/helm" "$BIN/helm" ;;
    kind-*)          curl -fsSLo /tmp/kind "https://kind.sigs.k8s.io/dl/$KIND_VERSION/kind-$PLATEFORME-$ARCH"
                     $SUDO install -m 0755 /tmp/kind "$BIN/kind" ;;
  esac
}

# 4. Vérifier chaque outil (kind seulement pour la variante 8 Go)
OUTILS="terraform ansible multipass kubectl helm"
[ "${VARIANTE:-multipass}" = kind ] && OUTILS="terraform ansible kubectl helm kind"
for outil in $OUTILS; do
  command -v "$outil" >/dev/null || installer "$outil"
done
 
# 5. Afficher les versions
echo "Outils de l'atelier ($DISTRO, $ARCH) :"
for outil in $OUTILS; do
  case $outil in
    terraform) v=$(terraform version | head -1) ;;
    ansible)   v=$(ansible --version | head -1) ;;
    multipass) v=$(multipass version | head -1) ;;
    kubectl)   v=$(kubectl version --client | head -1) ;;
    helm)      v=$(helm version --short) ;;
    kind)      v=$(kind version) ;;
  esac
  printf "  %-10s %s\n" "$outil" "$v"
done