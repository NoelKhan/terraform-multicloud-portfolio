# Terraform GCP Modules
# Reusable Google Cloud infrastructure modules

# ============================================
# GCP VPC MODULE
# ============================================
# modules/gcp-vpc/main.tf

variable "network_name" {
  type = string
}

variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "subnets" {
  type = list(object({
    name          = string
    ip_cidr_range = string
    region        = string
    secondary_ranges = list(object({
      range_name    = string
      ip_cidr_range = string
    }))
  }))
  default = []
}

resource "google_compute_network" "this" {
  name                    = var.network_name
  project                 = var.project_id
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

resource "google_compute_subnetwork" "this" {
  for_each = { for subnet in var.subnets : subnet.name => subnet }

  name          = each.value.name
  project       = var.project_id
  ip_cidr_range = each.value.ip_cidr_range
  region        = each.value.region
  network       = google_compute_network.this.id

  private_ip_google_access = true

  dynamic "secondary_ip_range" {
    for_each = each.value.secondary_ranges
    content {
      range_name    = secondary_ip_range.value.range_name
      ip_cidr_range = secondary_ip_range.value.ip_cidr_range
    }
  }

  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_router" "this" {
  name    = "${var.network_name}-router"
  project = var.project_id
  region  = var.region
  network = google_compute_network.this.id

  bgp {
    asn = 64514
  }
}

resource "google_compute_router_nat" "this" {
  name                               = "${var.network_name}-nat"
  project                            = var.project_id
  router                             = google_compute_router.this.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

resource "google_compute_firewall" "allow_internal" {
  name    = "${var.network_name}-allow-internal"
  project = var.project_id
  network = google_compute_network.this.name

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

  source_ranges = [for subnet in var.subnets : subnet.ip_cidr_range]
}

resource "google_compute_firewall" "allow_ssh_iap" {
  name    = "${var.network_name}-allow-ssh-iap"
  project = var.project_id
  network = google_compute_network.this.name

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["35.235.240.0/20"] # IAP range
}

output "network_id" {
  value = google_compute_network.this.id
}

output "network_name" {
  value = google_compute_network.this.name
}

output "subnet_ids" {
  value = { for k, v in google_compute_subnetwork.this : k => v.id }
}

# ============================================
# GKE MODULE
# ============================================
# modules/gke/main.tf

variable "cluster_name" {
  type = string
}

variable "gke_version" {
  type    = string
  default = "1.28"
}

variable "gke_network" {
  type = string
}

variable "gke_subnetwork" {
  type = string
}

variable "pods_range_name" {
  type = string
}

variable "services_range_name" {
  type = string
}

variable "node_pools" {
  type = map(object({
    machine_type   = string
    min_count      = number
    max_count      = number
    disk_size_gb   = number
    disk_type      = string
    preemptible    = bool
    spot           = bool
    labels         = map(string)
    taints = list(object({
      key    = string
      value  = string
      effect = string
    }))
  }))
  default = {}
}

resource "google_container_cluster" "this" {
  name     = var.cluster_name
  project  = var.project_id
  location = var.region

  # Remove default node pool
  remove_default_node_pool = true
  initial_node_count       = 1

  network    = var.gke_network
  subnetwork = var.gke_subnetwork

  min_master_version = var.gke_version

  ip_allocation_policy {
    cluster_secondary_range_name  = var.pods_range_name
    services_secondary_range_name = var.services_range_name
  }

  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false
    master_ipv4_cidr_block  = "172.16.0.0/28"
  }

  master_authorized_networks_config {
    cidr_blocks {
      cidr_block   = "0.0.0.0/0"
      display_name = "All"
    }
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  release_channel {
    channel = "REGULAR"
  }

  logging_config {
    enable_components = ["SYSTEM_COMPONENTS", "WORKLOADS"]
  }

  monitoring_config {
    enable_components = ["SYSTEM_COMPONENTS"]
    managed_prometheus {
      enabled = true
    }
  }

  maintenance_policy {
    daily_maintenance_window {
      start_time = "03:00"
    }
  }

  addons_config {
    http_load_balancing {
      disabled = false
    }
    horizontal_pod_autoscaling {
      disabled = false
    }
    gce_persistent_disk_csi_driver_config {
      enabled = true
    }
  }

  network_policy {
    enabled = true
  }
}

resource "google_container_node_pool" "this" {
  for_each = var.node_pools

  name       = each.key
  project    = var.project_id
  location   = var.region
  cluster    = google_container_cluster.this.name
  node_count = null

  autoscaling {
    min_node_count = each.value.min_count
    max_node_count = each.value.max_count
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    machine_type = each.value.machine_type
    disk_size_gb = each.value.disk_size_gb
    disk_type    = each.value.disk_type
    preemptible  = each.value.preemptible
    spot         = each.value.spot

    labels = each.value.labels

    dynamic "taint" {
      for_each = each.value.taints
      content {
        key    = taint.value.key
        value  = taint.value.value
        effect = taint.value.effect
      }
    }

    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }

    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]
  }

  lifecycle {
    ignore_changes = [
      node_count,
    ]
  }
}

output "cluster_endpoint" {
  value     = google_container_cluster.this.endpoint
  sensitive = true
}

output "cluster_ca_certificate" {
  value     = google_container_cluster.this.master_auth[0].cluster_ca_certificate
  sensitive = true
}

output "gke_cluster_name" {
  value = google_container_cluster.this.name
}

# ============================================
# CLOUD SQL MODULE
# ============================================
# modules/cloud-sql/main.tf

variable "instance_name" {
  type = string
}

variable "database_version" {
  type    = string
  default = "POSTGRES_15"
}

variable "tier" {
  type    = string
  default = "db-f1-micro"
}

variable "disk_size" {
  type    = number
  default = 10
}

variable "disk_type" {
  type    = string
  default = "PD_SSD"
}

variable "availability_type" {
  type    = string
  default = "ZONAL"
}

variable "backup_enabled" {
  type    = bool
  default = true
}

variable "private_network" {
  type = string
}

variable "database_flags" {
  type = list(object({
    name  = string
    value = string
  }))
  default = []
}

resource "google_sql_database_instance" "this" {
  name             = var.instance_name
  project          = var.project_id
  region           = var.region
  database_version = var.database_version

  deletion_protection = false

  settings {
    tier              = var.tier
    disk_size         = var.disk_size
    disk_type         = var.disk_type
    availability_type = var.availability_type
    disk_autoresize   = true

    ip_configuration {
      ipv4_enabled    = false
      private_network = var.private_network
      require_ssl     = true
    }

    backup_configuration {
      enabled                        = var.backup_enabled
      point_in_time_recovery_enabled = true
      start_time                     = "03:00"
      backup_retention_settings {
        retained_backups = 7
      }
    }

    maintenance_window {
      day          = 7
      hour         = 3
      update_track = "stable"
    }

    insights_config {
      query_insights_enabled  = true
      query_string_length     = 1024
      record_application_tags = true
      record_client_address   = true
    }

    dynamic "database_flags" {
      for_each = var.database_flags
      content {
        name  = database_flags.value.name
        value = database_flags.value.value
      }
    }
  }
}

resource "google_sql_database" "default" {
  name     = "default"
  project  = var.project_id
  instance = google_sql_database_instance.this.name
}

resource "random_password" "sql_password" {
  length  = 24
  special = true
}

resource "google_sql_user" "admin" {
  name     = "admin"
  project  = var.project_id
  instance = google_sql_database_instance.this.name
  password = random_password.sql_password.result
}

resource "google_secret_manager_secret" "sql_password" {
  secret_id = "${var.instance_name}-password"
  project   = var.project_id

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "sql_password" {
  secret      = google_secret_manager_secret.sql_password.id
  secret_data = random_password.sql_password.result
}

output "connection_name" {
  value = google_sql_database_instance.this.connection_name
}

output "private_ip_address" {
  value = google_sql_database_instance.this.private_ip_address
}

# ============================================
# GCS MODULE
# ============================================
# modules/gcs/main.tf

variable "bucket_name" {
  type = string
}

variable "location" {
  type    = string
  default = "US"
}

variable "storage_class" {
  type    = string
  default = "STANDARD"
}

variable "bucket_versioning" {
  type    = bool
  default = true
}

variable "gcs_lifecycle_rules" {
  type = list(object({
    action_type          = string
    action_storage_class = string
    condition_age        = number
    condition_with_state = string
  }))
  default = []
}

resource "google_storage_bucket" "this" {
  name          = var.bucket_name
  project       = var.project_id
  location      = var.location
  storage_class = var.storage_class
  force_destroy = false

  uniform_bucket_level_access = true

  versioning {
    enabled = var.bucket_versioning
  }

  dynamic "lifecycle_rule" {
    for_each = var.gcs_lifecycle_rules
    content {
      action {
        type          = lifecycle_rule.value.action_type
        storage_class = lifecycle_rule.value.action_storage_class
      }
      condition {
        age        = lifecycle_rule.value.condition_age
        with_state = lifecycle_rule.value.condition_with_state
      }
    }
  }

  logging {
    log_bucket        = google_storage_bucket.logs.name
    log_object_prefix = var.bucket_name
  }
}

resource "google_storage_bucket" "logs" {
  name          = "${var.bucket_name}-logs"
  project       = var.project_id
  location      = var.location
  storage_class = "STANDARD"
  force_destroy = true

  uniform_bucket_level_access = true

  lifecycle_rule {
    action {
      type = "Delete"
    }
    condition {
      age = 90
    }
  }
}

output "bucket_url" {
  value = google_storage_bucket.this.url
}

output "bucket_self_link" {
  value = google_storage_bucket.this.self_link
}

# ============================================
# CLOUD FUNCTION MODULE
# ============================================
# modules/cloud-function/main.tf

variable "function_name" {
  type = string
}

variable "description" {
  type    = string
  default = ""
}

variable "function_runtime" {
  type    = string
  default = "nodejs18"
}

variable "entry_point" {
  type = string
}

variable "source_bucket" {
  type = string
}

variable "source_object" {
  type = string
}

variable "function_memory" {
  type    = number
  default = 256
}

variable "function_timeout" {
  type    = number
  default = 60
}

variable "function_environment_variables" {
  type    = map(string)
  default = {}
}

variable "trigger_http" {
  type    = bool
  default = true
}

variable "event_trigger" {
  type = object({
    event_type = string
    resource   = string
  })
  default = null
}

resource "google_cloudfunctions_function" "this" {
  name        = var.function_name
  project     = var.project_id
  region      = var.region
  description = var.description
  runtime     = var.function_runtime
  entry_point = var.entry_point

  available_memory_mb = var.function_memory
  timeout             = var.function_timeout

  source_archive_bucket = var.source_bucket
  source_archive_object = var.source_object

  environment_variables = var.function_environment_variables

  dynamic "event_trigger" {
    for_each = var.event_trigger != null ? [var.event_trigger] : []
    content {
      event_type = event_trigger.value.event_type
      resource   = event_trigger.value.resource
    }
  }

  trigger_http = var.trigger_http

  ingress_settings = "ALLOW_ALL"
}

resource "google_cloudfunctions_function_iam_member" "invoker" {
  count          = var.trigger_http ? 1 : 0
  project        = var.project_id
  region         = var.region
  cloud_function = google_cloudfunctions_function.this.name
  role           = "roles/cloudfunctions.invoker"
  member         = "allUsers"
}

output "function_https_trigger_url" {
  value = var.trigger_http ? google_cloudfunctions_function.this.https_trigger_url : null
}

output "cloud_function_name" {
  value = google_cloudfunctions_function.this.name
}

# ============================================
# PUB/SUB MODULE
# ============================================
# modules/pubsub/main.tf

variable "topic_name" {
  type = string
}

variable "subscriptions" {
  type = list(object({
    name                       = string
    ack_deadline_seconds       = number
    message_retention_duration = string
    push_endpoint              = string
    filter                     = string
  }))
  default = []
}

resource "google_pubsub_topic" "this" {
  name    = var.topic_name
  project = var.project_id

  message_retention_duration = "604800s" # 7 days
}

resource "google_pubsub_topic" "dead_letter" {
  name    = "${var.topic_name}-dead-letter"
  project = var.project_id
}

resource "google_pubsub_subscription" "this" {
  for_each = { for sub in var.subscriptions : sub.name => sub }

  name    = each.value.name
  project = var.project_id
  topic   = google_pubsub_topic.this.name

  ack_deadline_seconds       = each.value.ack_deadline_seconds
  message_retention_duration = each.value.message_retention_duration

  dynamic "push_config" {
    for_each = each.value.push_endpoint != "" ? [1] : []
    content {
      push_endpoint = each.value.push_endpoint
    }
  }

  filter = each.value.filter != "" ? each.value.filter : null

  dead_letter_policy {
    dead_letter_topic     = google_pubsub_topic.dead_letter.id
    max_delivery_attempts = 5
  }

  retry_policy {
    minimum_backoff = "10s"
    maximum_backoff = "600s"
  }

  expiration_policy {
    ttl = ""
  }
}

output "topic_id" {
  value = google_pubsub_topic.this.id
}

output "subscription_ids" {
  value = { for k, v in google_pubsub_subscription.this : k => v.id }
}
