# GCP Staging Environment
# Regional GKE with 2 node pools, private nodes, Workload Identity,
# Cloud SQL HA, Artifact Registry, Secret Manager.
# Mirrors prod topology at 50% scale for pre-prod validation.

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 5.0"
    }
  }

  backend "gcs" {
    bucket = "terraform-state-portfolio-staging"
    prefix = "gcp/staging/terraform.tfstate"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

provider "google-beta" {
  project = var.project_id
  region  = var.region
}

locals {
  environment = "staging"
  name_prefix = "${var.project_name}-${local.environment}"

  labels = {
    environment = local.environment
    project     = var.project_name
    managed_by  = "terraform"
    owner       = "platform-team"
    cost_centre = "staging"
  }
}

# ─────────────────────────────────────────────────────────────────────────────
# VPC Network — Staging (non-overlapping: dev 10.10, staging 10.15, prod 10.20)
# ─────────────────────────────────────────────────────────────────────────────

module "vpc" {
  source = "../../../modules/gcp/vpc"

  name        = "${local.name_prefix}-vpc"
  project_id  = var.project_id
  region      = var.region
  environment = local.environment

  subnet_cidr           = "10.15.0.0/20"
  pods_cidr             = "10.15.16.0/20"
  services_cidr         = "10.15.32.0/22"
  private_services_cidr = "10.15.36.0/24"

  enable_cloud_nat = true
  nat_log_config   = "ERRORS_ONLY"

  labels = local.labels
}

# ─────────────────────────────────────────────────────────────────────────────
# GKE Cluster — Staging (regional 3-zone, private nodes, no public endpoint)
# ─────────────────────────────────────────────────────────────────────────────

module "gke" {
  source = "../../../modules/gcp/gke"

  name        = "${local.name_prefix}-gke"
  project_id  = var.project_id
  region      = var.region
  environment = local.environment

  network    = module.vpc.network_name
  subnetwork = module.vpc.subnet_name

  pods_range_name     = module.vpc.pods_range_name
  services_range_name = module.vpc.services_range_name

  kubernetes_version = var.kubernetes_version

  # Staging: regional (3-zone) to mirror prod HA topology
  regional               = true
  zones                  = ["${var.region}-a", "${var.region}-b", "${var.region}-c"]
  enable_private_nodes   = true
  enable_private_endpoint = false    # Staging: allow public API with auth (team needs access)
  master_ipv4_cidr_block = "172.16.2.0/28"

  master_authorized_networks = [
    {
      cidr_block   = var.admin_cidr_block
      display_name = "staging-admin"
    }
  ]

  node_pools = [
    {
      name               = "general"
      machine_type       = "e2-standard-4"    # below prod n2-standard-4 for cost
      node_count         = 1                  # per zone
      min_count          = 1
      max_count          = 6
      disk_size_gb       = 80
      disk_type          = "pd-ssd"
      image_type         = "COS_CONTAINERD"
      auto_repair        = true
      auto_upgrade       = true
      spot               = false   # No spot in staging – parity with prod behaviour
    },
    {
      name               = "data"
      machine_type       = "n2-highmem-2"
      node_count         = 0
      min_count          = 0
      max_count          = 3
      disk_size_gb       = 80
      disk_type          = "pd-ssd"
      image_type         = "COS_CONTAINERD"
      auto_repair        = true
      auto_upgrade       = true
      spot               = false
    }
  ]

  enable_workload_identity = true
  workload_pool            = "${var.project_id}.svc.id.goog"

  labels     = local.labels
  depends_on = [module.vpc]
}

# ─────────────────────────────────────────────────────────────────────────────
# Artifact Registry — Docker image repository for staging
# ─────────────────────────────────────────────────────────────────────────────

resource "google_artifact_registry_repository" "main" {
  provider      = google-beta
  location      = var.region
  repository_id = "${local.name_prefix}-repo"
  description   = "Docker images for staging environment"
  format        = "DOCKER"

  # Cleanup old images automatically (keep last 20 tags per package)
  cleanup_policies {
    id     = "keep-tagged-releases"
    action = "KEEP"
    condition {
      tag_state    = "TAGGED"
      newer_version_count = 20
    }
  }

  labels = local.labels
}

# ─────────────────────────────────────────────────────────────────────────────
# Cloud SQL — PostgreSQL with HA (mirrors prod, smaller tier)
# ─────────────────────────────────────────────────────────────────────────────

module "cloud_sql" {
  source = "../../../modules/gcp/cloud-sql"

  project_id     = var.project_id
  name           = var.project_name
  environment    = local.environment
  region         = var.region
  vpc_network_id = module.vpc.network_self_link

  postgres_version = "POSTGRES_15"
  tier             = "db-custom-2-7680"   # 2 vCPU / 7.5 GB – below prod
  disk_size_gb     = 50

  deletion_protection = true    # Protect staging DB from accidental destroy
  databases           = ["app", "analytics"]

  # One read replica for query offloading
  read_replicas = {
    "r1" = {}
  }

  backup_start_time            = "03:00"
  backup_region                = "us-east1"
  retained_backups             = 14
  transaction_log_retention_days = 7

  create_alarms = true
  alert_email   = var.alert_email

  labels = local.labels

  depends_on = [module.vpc]
}

# ─────────────────────────────────────────────────────────────────────────────
# Secret Manager — application secrets
# ─────────────────────────────────────────────────────────────────────────────

resource "google_secret_manager_secret" "db_password" {
  secret_id = "${local.name_prefix}-db-password"
  project   = var.project_id

  replication {
    auto {}
  }

  labels = local.labels
}

resource "google_secret_manager_secret" "api_key" {
  secret_id = "${local.name_prefix}-api-key"
  project   = var.project_id

  replication {
    auto {}
  }

  labels = local.labels
}

# ─────────────────────────────────────────────────────────────────────────────
# Cloud Monitoring — uptime checks + alert policy
# ─────────────────────────────────────────────────────────────────────────────

resource "google_monitoring_uptime_check_config" "api" {
  project      = var.project_id
  display_name = "${local.name_prefix}-api-uptime"
  timeout      = "10s"
  period       = "60s"

  http_check {
    path           = "/health"
    port           = "443"
    use_ssl        = true
    validate_ssl   = true
    request_method = "GET"
  }

  monitored_resource {
    type   = "uptime_url"
    labels = { host = var.api_hostname }
  }
}

# ─────────────────────────────────────────────────────────────────────────────
# Outputs
# ─────────────────────────────────────────────────────────────────────────────

output "vpc_network_name"          { value = module.vpc.network_name }
output "gke_cluster_name"          { value = module.gke.cluster_name }
output "gke_cluster_endpoint"      { value = module.gke.cluster_endpoint }
output "artifact_registry_url"     { value = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.main.repository_id}" }
output "cloud_sql_connection_name" { value = module.cloud_sql.connection_name }
output "cloud_sql_private_ip"      { value = module.cloud_sql.private_ip_address }
