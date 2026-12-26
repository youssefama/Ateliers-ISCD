#!/usr/bin/env bash
# Point d'entrée unique de l'atelier.
#   ./plateforme.sh up        : crée les machines, installe Kubernetes, déploie la plateforme
#   ./plateforme.sh verifier  : contrôle toute la chaîne
#   ./plateforme.sh down      : détruit tout
# Variante pour un poste de 8 Go : VARIANTE=kind ./plateforme.sh up
set -euo pipefail
cd "$(dirname "$0")"
VARIANTE="${VARIANTE:-multipass}"
TF="terraform -chdir=terraform/$VARIANTE"
 
case "${1:-}" in
  outils)
    ./outils/installer_outils.sh ;;
  up)
    ./outils/installer_outils.sh
    $TF init -input=false
    $TF apply -auto-approve -input=false
    cd ansible
    ansible-galaxy collection install -r requirements.yml
    ansible-playbook site.yml
    cd ..
    ./verifier.sh ;;
  verifier)
    ./verifier.sh ;;
  down)
    $TF destroy -auto-approve -input=false
    rm -f kubeconfig ;;
  *)
    echo "Usage : ./plateforme.sh outils | up | verifier | down"
    exit 1 ;;
esac