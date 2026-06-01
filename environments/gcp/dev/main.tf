# GCP Development Environment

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
    bucket = "terraform-state-portfolio-dev"
    prefix = "gcp/dev/terraform.tfstate"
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
  environment = "dev"
  name_prefix = "${var.project_name}-${local.environment}"

  labels = {
    environment = local.environment
    project     = var.project_name
    managed_by  = "terraform"
    owner       = "platform-team"
  }
}

# ─────────────────────────────────────────────────────────────────────────────
# VPC Network
# ─────────────────────────────────────────────────────────────────────────────

module "vpc" {
  source = "../../../modules/gcp/vpc"

  name        = "${local.name_prefix}-vpc"
  project_id  = var.project_id
  region      = var.region
  environment = local.environment

  subnet_cidr            = "10.10.0.0/20"
  pods_cidr              = "10.10.16.0/20"    # Secondary range for GKE pods
  services_cidr          = "10.10.32.0/22"    # Secondary range for GKE services
  private_services_cidr  = "10.10.36.0/24"    # For Cloud SQL private IP

  enable_cloud_nat       = true   # Dev: outbound internet via NAT (no public IPs)
  nat_log_config         = "ERRORS_ONLY"

  labels = local.labels
}

# ─────────────────────────────────────────────────────────────────────────────
# GKE Cluster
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

  # Dev: single-zone, smaller nodes
  regional               = false
  zones                  = ["${var.region}-a"]
  enable_private_nodes   = true
  enable_private_endpoint = false    # Dev: allow public endpoint with auth
  master_ipv4_cidr_block = "172.16.0.32/28"

  master_authorized_networks = [
    {
      cidr_block   = "0.0.0.0/0"  # Dev: open to all. Prod: restrict to corp IPs.
      display_name = "dev-all"
    }
  ]

  # Smaller nodes for dev
  node_pools = [
    {
      name               = "general"
      machine_type       = "e2-standard-2"
      node_count         = 1
      min_count          = 1
      max_count          = 4
      disk_size_gb       = 50
      disk_type          = "pd-standard"
      image_type         = "COS_CONTAINERD"
      auto_repair        = true
      auto_upgrade       = true
      spot               = true   # Dev: use spot VMs (preemptible) for cost
    }
  ]

  enable_workload_identity = true
  workload_pool            = "${var.project_id}.svc.id.goog"

  labels = local.labels
  depends_on = [module.vpc]
}

# ─────────────────────────────────────────────────────────────────────────────
# Artifact Registry (replaces Container Registry)
# ─────────────────────────────────────────────────────────────────────────────

resource "google_artifact_registry_repository" "main" {
  provider      = google-beta
  location      = var.region
  repository_id = "${local.name_prefix}-repo"
  description   = "Docker image repository for dev"
  format        = "DOCKER"

  labels = local.labels
}

# ─────────────────────────────────────────────────────────────────────────────
# Secret Manager (GCP secrets management)
# ─────────────────────────────────────────────────────────────────────────────

resource "google_secret_manager_secret" "db_password" {
  secret_id = "${local.name_prefix}-db-password"
  project   = var.project_id

  replication {
    auto {}
  }

  labels = local.labels
}

# ─────────────────────────────────────────────────────────────────────────────
# Cloud SQL (PostgreSQL) — Dev
# ─────────────────────────────────────────────────────────────────────────────

resource "google_sql_database_instance" "main" {
  name             = "${local.name_prefix}-pg"
  project          = var.project_id
  region           = var.region
  database_version = "POSTGRES_15"

  deletion_protection = false   # Dev: allow easy deletion

  settings {
    tier              = "db-f1-micro"   # Cheapest tier for dev
    availability_type = "ZONAL"         # Single zone (not HA) for dev

    disk_autoresize     = true
    disk_autoresize_limit = 50   # GB cap
    disk_size           = 10
    disk_type           = "PD_SSD"

    backup_configuration {
      enabled                        = true
      start_time                     = "03:00"
      point_in_time_recovery_enabled = false   # Dev: save cost
    }

    ip_configuration {
      ipv4_enabled    = false   # Private IP only
      private_network = module.vpc.network_id
    }

    insights_config {
      query_insights_enabled = true
    }
  }

  depends_on = [module.vpc]
}

resource "google_sql_database" "app" {
  name     = "app"
  instance = google_sql_database_instance.main.name
  project  = var.project_id
}

# ─────────────────────────────────────────────────────────────────────────────
# Cloud Run (serverless jobs — dev convenience)
# ─────────────────────────────────────────────────────────────────────────────

module "cloud_run_api" {
  source = "../../../modules/gcp/cloud-run"

  name        = "${local.name_prefix}-api"
  project_id  = var.project_id
  region      = var.region
  environment = local.environment

  image           = "gcr.io/${var.project_id}/${local.name_prefix}-api:latest"
  container_port  = 8080
  min_instances   = 0    # Dev: scale to zero
  max_instances   = 3
  cpu             = "1"
  memory          = "512Mi"

  allow_unauthenticated = false   # Require IAM auth even in dev

  labels = local.labels
}
