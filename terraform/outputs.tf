# Virtual machine names

output "instance_names" {
  description = "Names of deployed virtual machines"

  value = {
    for key, instance in cloudstack_instance.servers :
    key => instance.name
  }
}

# Virtual machine IP addresses

output "instance_ips" {
  description = "Private IP addresses of deployed virtual machines"

  value = {
    for key, instance in cloudstack_instance.servers :
    key => instance.ip_address
  }
}

# Virtual machine IDs

output "instance_ids" {
  description = "IDs of deployed virtual machines"

  value = {
    for key, instance in cloudstack_instance.servers :
    key => instance.id
  }
}