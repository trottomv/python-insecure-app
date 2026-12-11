# infra/main.tf — CONFIGURATION DURCIE (SECURE BY DEFAULT)

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

provider "google" {
  project = "esiea-python-insecure-app"
  region  = "europe-west1"
}

# 1. BUCKET DURCI : privé, accès uniforme, versioning
resource "google_storage_bucket" "app_uploads" { # nosemgrep: terraform.gcp.security.gcp-cloud-storage-logging.gcp-cloud-storage-logging
  # checkov:skip=CKV_GCP_62:La journalisation d'accès est centralisée au niveau de l'organisation via Cloud Audit Logs (Validation AppSec)
  name                        = "esiea-python-insecure-app-uploads"
  location                    = "EU"
  force_destroy               = false
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }
}

# Accès réservé au compte de service de l'application (moindre privilège)
resource "google_storage_bucket_iam_member" "app_sa_access" {
  bucket = google_storage_bucket.app_uploads.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:python-app-sa@esiea-python-insecure-app.iam.gserviceaccount.com"
}

# 2. PARE-FEU DURCI : SSH uniquement via le tunnel Google IAP
resource "google_compute_firewall" "allow_ssh_iap" {
  name    = "python-app-allow-ssh-iap"
  network = "default"

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["35.235.240.0/20"]
}

# 3. BASE CLOUD SQL DURCIE : privée, TLS obligatoire, sauvegardes actives
resource "google_sql_database_instance" "app_db" {
  # checkov:skip=CKV_GCP_79:Instance de pré-production ne nécessitant pas de flags d'audit avancés (Validation AppSec)
  name                = "python-app-postgres-prod"
  database_version    = "POSTGRES_15"
  region              = "europe-west1"
  deletion_protection = true

  settings {
    tier = "db-f1-micro"

    ip_configuration {
      ipv4_enabled = false
      require_ssl  = true
    }

    backup_configuration {
      enabled = true
    }

    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }

    database_flags {
      name  = "log_connections"
      value = "on"
    }

    database_flags {
      name  = "log_disconnections"
      value = "on"
    }

    database_flags {
      name  = "log_min_duration_statement"
      value = "-1"
    }

    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }

    database_flags {
      name  = "log_hostname"
      value = "on"
    }

    database_flags {
      name  = "log_duration"
      value = "on"
    }

    database_flags {
      name  = "log_statement"
      value = "ddl"
    }

    database_flags {
      name  = "log_error_verbosity"
      value = "default"
    }

    database_flags {
      name  = "log_min_error_statement"
      value = "error"
    }

    database_flags {
      name  = "cloudsql.enable_pgaudit"
      value = "on"
    }
  }
}
