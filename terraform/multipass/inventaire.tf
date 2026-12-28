# Terraform écrit lui-même l'inventaire Ansible à partir des adresses réelles.
resource "local_file" "inventaire" {
  filename = "${path.module}/../../ansible/inventaire.ini"
  content = templatefile("${path.module}/inventaire.ini.tftpl", {
    machines = local.machines
    ip       = { for nom, d in data.external.ip : nom => d.result.ip }
  })
}