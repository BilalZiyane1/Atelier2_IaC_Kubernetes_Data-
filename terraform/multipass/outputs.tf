# Les adresses des machines, affichées après apply et lues par l'inventaire.
output "adresses_ip" {
  value = { for nom, d in data.external.ip : nom => d.result.ip }
}