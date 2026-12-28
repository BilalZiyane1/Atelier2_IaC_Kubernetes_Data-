# 1. Une paire de clés SSH, générée par Terraform.
resource "tls_private_key" "ssh" {
  algorithm = "ED25519"
}
 
# 2. La clé privée est écrite sur le poste, pour Ansible.
resource "local_sensitive_file" "cle_privee" {
  content         = tls_private_key.ssh.private_key_openssh
  filename        = "${path.module}/../../.ssh/id_ed25519"
  file_permission = "0600"
}

# 3. Le fichier cloud-init qui injecte la clé publique au premier démarrage.
resource "local_file" "cloud_init" {
  content = templatefile("${path.module}/cloud-init.yaml.tftpl", {
    cle_publique = tls_private_key.ssh.public_key_openssh
  })
  filename = "${path.module}/.generated/cloud-init.yaml"
}

# 4. La liste des machines : un plan de contrôle et var.nb_workers nœuds de travail.
locals {
  machines = merge(
    { "${var.prefixe}-cp" = "control_plane" },
    { for i in range(var.nb_workers) : "${var.prefixe}-worker-${i + 1}" => "workers" }
  )
}
 
# 5. Une machine Multipass par élément de la liste.
resource "terraform_data" "machine" {
  for_each = local.machines
 
  # Si l'une de ces valeurs change, la machine est détruite puis recréée.
  triggers_replace = [var.image, var.cpus, var.memoire, var.disque, local_file.cloud_init.content]
 
  # Valeur conservée dans le state, relue au moment de la destruction.
  input = each.key
 
  provisioner "local-exec" {
    command = "multipass launch ${var.image} --name ${each.key} --cpus ${var.cpus} --memory ${var.memoire} --disk ${var.disque} --cloud-init ${local_file.cloud_init.filename} --timeout 900 > /dev/null"
  }
 
  provisioner "local-exec" {
    when    = destroy
    command = "multipass delete --purge ${self.input}"
  }
}

# 6. L'adresse IP de chaque machine, lue auprès de Multipass une fois la machine créée.
data "external" "ip" {
  for_each = terraform_data.machine
  program  = ["bash", "${path.module}/ip_machine.sh", each.key]
}