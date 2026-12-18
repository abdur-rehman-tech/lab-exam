terraform {
  required_version = ">= 1.3"
  required_providers {
    null = {
      source  = "hashicorp/null"
      version = "~> 3.2"
    }
  }
}

variable "lab_password" {
  description = "Password for the lab test accounts (min 8 characters, not your real password)"
  type        = string
  sensitive   = true
  validation {
    condition     = length(var.lab_password) >= 8
    error_message = "Use at least 8 characters."
  }
}

locals {
  ps      = ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File"]
  scripts = "${path.module}/scripts"
}

# 1. Install IIS
resource "null_resource" "iis_install" {
  triggers = { script = filemd5("${local.scripts}/install-iis.ps1") }
  provisioner "local-exec" {
    interpreter = local.ps
    command     = "${local.scripts}/install-iis.ps1"
  }
}

# 2a. Test accounts (Terraform hides this output because the password is sensitive)
resource "null_resource" "lab_accounts" {
  triggers = { script = filemd5("${local.scripts}/create-accounts.ps1") }
  provisioner "local-exec" {
    interpreter = local.ps
    command     = "${local.scripts}/create-accounts.ps1"
    environment = { LAB_PASSWORD = var.lab_password }
  }
}

# 2b. C:\LabData + NTFS permissions
resource "null_resource" "labdata_ntfs" {
  depends_on = [null_resource.lab_accounts]
  triggers   = { script = filemd5("${local.scripts}/set-ntfs.ps1") }
  provisioner "local-exec" {
    interpreter = local.ps
    command     = "${local.scripts}/set-ntfs.ps1"
  }
}

# 3. Website
resource "null_resource" "website" {
  depends_on = [null_resource.iis_install]
  triggers = {
    script = filemd5("${local.scripts}/deploy-site.ps1")
    page   = filemd5("${path.module}/site/index.html")
  }
  provisioner "local-exec" {
    interpreter = local.ps
    command     = "${local.scripts}/deploy-site.ps1"
  }
}

# 4. Backup of IIS config + web files to C:\Backups
resource "null_resource" "iis_backup" {
  depends_on = [null_resource.website]
  triggers = {
    script  = filemd5("${local.scripts}/backup-iis.ps1")
    website = null_resource.website.id
  }
  provisioner "local-exec" {
    interpreter = local.ps
    command     = "${local.scripts}/backup-iis.ps1"
  }
}

output "portal_urls" {
  value = ["http://192.168.88.11", "http://cybercorp.local", "http://192.168.88.1:8080"]
}
