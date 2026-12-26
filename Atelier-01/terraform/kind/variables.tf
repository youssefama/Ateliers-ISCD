# Variante pour un poste de 8 Go : les nœuds sont des conteneurs Docker.
variable "nb_workers" {
  description = "Nombre de nœuds de travail Kubernetes"
  type        = number
  default     = 2
}
 
variable "image_noeud" {
  description = "Image kind des nœuds (Kubernetes 1.36)"
  type        = string
  default     = "kindest/node:v1.36.4"
}