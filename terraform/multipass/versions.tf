terraform {
  required_version = ">= 1.9"
  required_providers {
    tls      = { source = "hashicorp/tls", version = "4.4.2" }
    local    = { source = "hashicorp/local", version = "2.9.1" }
    external = { source = "hashicorp/external", version = "2.4.2" }
  }
}