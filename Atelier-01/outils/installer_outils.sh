#!/usr/bin/env bash
# Vérifie les outils de l'atelier, installe ceux qui manquent et affiche leurs versions.
# Systèmes pris en charge : macOS (Homebrew), Linux Ubuntu, Windows avec WSL (Ubuntu).
set -euo pipefail
KUBECTL_VERSION=v1.36.8
HELM_VERSION=v4.3.3
KIND_VERSION=v0.31.0
 
# 1. Détecter le système et le processeur
case "$(uname -s)" in
  Darwin) OS=macos; PLATEFORME=darwin ;;
  Linux)  PLATEFORME=linux; if grep -qi microsoft /proc/version; then OS=wsl; else OS=linux; fi ;;
esac
case "$(uname -m)" in x86_64) ARCH=amd64 ;; *) ARCH=arm64 ;; esac
BIN=/usr/local/bin; SUDO=""; [ -w "$BIN" ] || SUDO=sudo

# 2. Sous WSL, Multipass est celui de Windows : on crée un relais "multipass"
#    qui traduit les chemins de fichiers Linux en chemins Windows.
if [ "$OS" = wsl ] && ! command -v multipass >/dev/null && command -v multipass.exe >/dev/null; then
  $SUDO tee "$BIN/multipass" >/dev/null <<'RELAIS'
#!/usr/bin/env bash
args=(); for a in "$@"; do [ -f "$a" ] && a="$(wslpath -w "$a")"; args+=("$a"); done
exec multipass.exe "${args[@]}"
RELAIS
  $SUDO chmod +x "$BIN/multipass"
fi
# 3. Installer un outil manquant
installer() {
  echo ">> Installation de $1"
  case "$1-$OS" in
    terraform-macos) brew install hashicorp/tap/terraform ;;
    terraform-*)     curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor --yes -o /usr/share/keyrings/hashicorp.gpg
                     echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" \
                       | sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null
                     sudo apt-get update -q && sudo apt-get install -y terraform ;;
    ansible-macos)   brew install ansible ;;
    ansible-*)       sudo apt-get update -q && sudo apt-get install -y ansible-core ;;
    multipass-macos) brew install --cask multipass ;;
    multipass-linux) sudo snap install multipass ;;
    multipass-wsl)   echo "Installez Multipass pour Windows depuis https://canonical.com/multipass, puis relancez."; exit 1 ;;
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
echo "Outils de l'atelier ($OS, $ARCH) :"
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