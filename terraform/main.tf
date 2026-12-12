
# Virtual machine configuration

locals {
  servers = {
    lb = {
      offering = var.small_offering_id
    }

    app1 = {
      offering = var.small_offering_id
    }

    app2 = {
      offering = var.small_offering_id
    }

    db = {
      offering = var.medium_offering_id
    }

    cache = {
      offering = var.small_offering_id
    }

    monitor = {
      offering = var.small_offering_id
    }
  }
}

# Register existing SSH public key

resource "cloudstack_ssh_keypair" "deploy" {
  name       = "${var.project_name}-deploy"
  public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}

# Create virtual machines

resource "cloudstack_instance" "servers" {
  for_each = local.servers

  name             = "${var.project_name}-${each.key}"
  display_name     = "${var.project_name}-${each.key}"
  service_offering = each.value.offering
  network_id       = var.network_id
  template         = var.template_id
  zone             = var.zone_id

  keypair = cloudstack_ssh_keypair.deploy.name
  expunge = true
}
