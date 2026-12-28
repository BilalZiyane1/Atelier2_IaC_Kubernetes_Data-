# Paramètres du projet : on modifie ces valeurs, jamais le code des ressources.
 
variable "prefixe" {
  description = "Préfixe du nom des machines"
  type        = string
  default     = "iscd"
}
 
variable "nb_workers" {
  description = "Nombre de nœuds de travail Kubernetes"
  type        = number
  default     = 2
}
 
variable "image" {
  description = "Version d'Ubuntu des machines"
  type        = string
  default     = "24.04"
}
 
variable "cpus" {
  description = "Nombre de vCPU par machine"
  type        = number
  default     = 2
}
 
variable "memoire" {
  description = "Mémoire de chaque machine"
  type        = string
  default     = "3G"
}
 
variable "disque" {
  description = "Taille du disque de chaque machine"
  type        = string
  default     = "20G"
}