# Un cluster kind : 1 plan de contrôle et var.nb_workers nœuds de travail.
resource "kind_cluster" "atelier" {
  name            = "iscd"
  node_image      = var.image_noeud
  kubeconfig_path = abspath("${path.module}/../../kubeconfig")
  wait_for_ready  = true
 
  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"
 
    node {
      role = "control-plane"
    }
 
    dynamic "node" {
      for_each = range(var.nb_workers)
      content {
        role = "worker"
      }
    }
  }
}
 
# L'inventaire Ansible : seulement le poste, puisqu'il n'y a pas de machine à configurer.
resource "local_file" "inventaire" {
  filename = "${path.module}/../../ansible/inventaire.ini"
  content  = <<-EOT
    # Fichier généré par Terraform (variante kind) : ne pas modifier à la main.
    [cluster]
 
    [all:vars]
    nb_noeuds=${var.nb_workers + 1}
  EOT
}