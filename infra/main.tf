# infra/main.tf — CONFIGURATION VULNÉRABLE (À CORRIGER)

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

# ERREUR 1 : accès uniforme désactivé (ACL permissives)
# ERREUR 2 : versioning désactivé
# ERREUR 3 : bucket public (allUsers)
resource "google_storage_bucket" "app_uploads" {
  name          = "esiea-python-insecure-app-uploads"
  location      = "EU"
  force_destroy = true

  uniform_bucket_level_access = false
}

resource "google_storage_bucket_iam_member" "public_access" {
  bucket = google_storage_bucket.app_uploads.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}

# ERREUR 4 : SSH (22) ouvert à tout Internet
resource "google_compute_firewall" "allow_ssh_world" {
  name    = "python-app-allow-ssh"
  network = "default"

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["0.0.0.0/0"]
}

# ERREUR 5 : base de données publique, sans TLS, sans sauvegardes
resource "google_sql_database_instance" "app_db" {
  name             = "python-app-postgres-prod"
  database_version = "POSTGRES_15"
  region           = "europe-west1"

  settings {
    tier = "db-f1-micro"

    ip_configuration {
      ipv4_enabled = true
      require_ssl  = false

      authorized_networks {
        name  = "all-internet"
        value = "0.0.0.0/0"
      }
    }

    backup_configuration {
      enabled = false
    }
  }
}
