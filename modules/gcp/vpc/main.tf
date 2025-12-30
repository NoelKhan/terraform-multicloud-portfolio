# GCP VPC Module
# Production-ready VPC with subnets and Cloud NAT

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

locals {
  network_name = "${var.name}-vpc"
  labels = merge(var.labels, {
    module      = "vpc"
    managed_by  = "terraform"
    environment = var.environment
  })
}

# ============================================================================
# VPC Network
# ============================================================================

resource "google_compute_network" "main" {
  name                            = local.network_name
  project                         = var.project_id
  auto_create_subnetworks         = false
  routing_mode                    = var.routing_mode
  delete_default_routes_on_create = var.delete_default_routes
  mtu                             = var.mtu
}

# ============================================================================
# Subnets
# ============================================================================

resource "google_compute_subnetwork" "main" {
  for_each = var.subnets

  name                     = each.key
  project                  = var.project_id
  network                  = google_compute_network.main.id
  region                   = each.value.region
  ip_cidr_range            = each.value.ip_cidr_range
  private_ip_google_access = each.value.private_ip_google_access

  dynamic "secondary_ip_range" {
    for_each = each.value.secondary_ip_ranges

    content {
      range_name    = secondary_ip_range.value.range_name
      ip_cidr_range = secondary_ip_range.value.ip_cidr_range
    }
  }

  dynamic "log_config" {
    for_each = each.value.flow_logs_enabled ? [1] : []

    content {
      aggregation_interval = "INTERVAL_5_SEC"
      flow_sampling        = 0.5
      metadata             = "INCLUDE_ALL_METADATA"
    }
  }
}

# ============================================================================
# Cloud Router (for NAT)
# ============================================================================

resource "google_compute_router" "main" {
  for_each = var.create_nat_gateway ? var.nat_regions : {}

  name    = "${var.name}-router-${each.key}"
  project = var.project_id
  network = google_compute_network.main.id
  region  = each.key

  bgp {
    asn = 64514
  }
}

# ============================================================================
# Cloud NAT
# ============================================================================

resource "google_compute_router_nat" "main" {
  for_each = var.create_nat_gateway ? var.nat_regions : {}

  name                               = "${var.name}-nat-${each.key}"
  project                            = var.project_id
  router                             = google_compute_router.main[each.key].name
  region                             = each.key
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# ============================================================================
# Firewall Rules
# ============================================================================

resource "google_compute_firewall" "allow_internal" {
  name    = "${var.name}-allow-internal"
  project = var.project_id
  network = google_compute_network.main.name

  allow {
    protocol = "icmp"
  }

  allow {
    protocol = "tcp"
    ports    = ["0-65535"]
  }

  allow {
    protocol = "udp"
    ports    = ["0-65535"]
  }

  source_ranges = [var.internal_cidr_range]
  priority      = 1000
}

resource "google_compute_firewall" "allow_ssh" {
  count = var.allow_ssh_from_iap ? 1 : 0

  name    = "${var.name}-allow-ssh-iap"
  project = var.project_id
  network = google_compute_network.main.name

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  # IAP IP ranges
  source_ranges = ["35.235.240.0/20"]
  target_tags   = ["allow-ssh"]
  priority      = 1000
}

resource "google_compute_firewall" "allow_http_https" {
  count = var.allow_http_https ? 1 : 0

  name    = "${var.name}-allow-http-https"
  project = var.project_id
  network = google_compute_network.main.name

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["http-server", "https-server"]
  priority      = 1000
}

resource "google_compute_firewall" "custom" {
  for_each = var.custom_firewall_rules

  name    = each.key
  project = var.project_id
  network = google_compute_network.main.name

  dynamic "allow" {
    for_each = each.value.allow

    content {
      protocol = allow.value.protocol
      ports    = allow.value.ports
    }
  }

  source_ranges = each.value.source_ranges
  target_tags   = each.value.target_tags
  priority      = each.value.priority
}

# ============================================================================
# Private Service Connection (for Cloud SQL, etc.)
# ============================================================================

resource "google_compute_global_address" "private_services" {
  count = var.enable_private_service_connection ? 1 : 0

  name          = "${var.name}-private-services"
  project       = var.project_id
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.main.id
}

resource "google_service_networking_connection" "private_services" {
  count = var.enable_private_service_connection ? 1 : 0

  network                 = google_compute_network.main.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_services[0].name]
}
