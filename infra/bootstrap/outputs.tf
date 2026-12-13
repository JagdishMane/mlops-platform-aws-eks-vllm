output "state_bucket" {
  description = "Name of the S3 bucket holding Terraform state for every layer."
  value       = aws_s3_bucket.state.id
}

output "backend_hcl" {
  description = "Contents for infra/backend.hcl (written by `make bootstrap`)."
  value       = <<-EOT
    bucket       = "${aws_s3_bucket.state.id}"
    region       = "${var.region}"
    encrypt      = true
    use_lockfile = true
  EOT
}
