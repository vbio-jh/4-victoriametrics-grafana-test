terraform {
  required_providers {
    vkcs = {
      source  = "vk-cs/vkcs"
      version = ">= 0.7.0"
    }
  }
}

provider "vkcs" {
  username   = var.vkcs_username
  password   = var.vkcs_password
  project_id = var.vkcs_project_id
  region     = "RegionOne"
}

variable "vkcs_username" { type = string }
variable "vkcs_password" {
  type      = string
  sensitive = true
}
variable "vkcs_project_id" { type = string }

data "vkcs_images_image" "ubuntu" {
  visibility = "public"
  default    = true
  properties = {
    mcs_os_distro  = "ubuntu"
    mcs_os_version = "22.04"
  }
}

data "vkcs_compute_flavor" "basic" {
  vcpus = 2
  ram   = 4096
}

data "vkcs_networking_network" "ext_net" {
  name = "ext-net"
}

resource "vkcs_networking_network" "mon_net" {
  name = "monitoring-net"
}

resource "vkcs_networking_subnet" "mon_subnet" {
  name       = "monitoring-subnet"
  network_id = vkcs_networking_network.mon_net.id
  cidr       = "192.168.30.0/24"
}

resource "vkcs_networking_router" "mon_router" {
  name                = "monitoring-router"
  external_network_id = data.vkcs_networking_network.ext_net.id
}

resource "vkcs_networking_router_interface" "mon_router_iface" {
  router_id = vkcs_networking_router.mon_router.id
  subnet_id = vkcs_networking_subnet.mon_subnet.id
}

# Группа безопасности (Firewall): открываем TCP порты 22, 3000, 8428, 9100
resource "vkcs_networking_secgroup" "mon_sg" {
  name        = "monitoring-secgroup"
  description = "Firewall rules for SSH, Grafana, VictoriaMetrics and Node Exporter"
}

resource "vkcs_networking_secgroup_rule" "tcp_ports" {
  for_each          = toset(["22", "3000", "8428", "9100"])
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = tonumber(each.value)
  port_range_max    = tonumber(each.value)
  remote_ip_prefix  = "0.0.0.0/0"
  security_group_id = vkcs_networking_secgroup.mon_sg.id
}

# Виртуальная машина Ubuntu 22.04, диск 20GB ceph-ssd, зона MS1
resource "vkcs_compute_instance" "ubuntu_vm" {
  name              = "Ubuntu-ivanov"
  flavor_id         = data.vkcs_compute_flavor.basic.id
  availability_zone = "MS1"
  security_group_ids = [
    vkcs_networking_secgroup.mon_sg.id
  ]

  block_device {
    uuid                  = data.vkcs_images_image.ubuntu.id
    source_type           = "image"
    destination_type      = "volume"
    volume_type           = "ceph-ssd"
    volume_size           = 20
    boot_index            = 0
    delete_on_termination = true
  }

  network {
    uuid = vkcs_networking_network.mon_net.id
  }

  depends_on = [vkcs_networking_router_interface.mon_router_iface]
}

# Назначение плавающего IP-адреса (Floating IP)
resource "vkcs_networking_floatingip" "vm_fip" {
  pool = data.vkcs_networking_network.ext_net.name
}

resource "vkcs_compute_floatingip_associate" "vm_fip_assoc" {
  floating_ip = vkcs_networking_floatingip.vm_fip.address
  instance_id = vkcs_compute_instance.ubuntu_vm.id
}

output "vm_floating_ip" {
  value = vkcs_networking_floatingip.vm_fip.address
}
