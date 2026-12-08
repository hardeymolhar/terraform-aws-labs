# global/s3/outputs.tf
#
# Only values declared here are visible to other folders that read this state
# with a terraform_remote_state data source.

output "s3_bucket_name" {
  description = "Name of the S3 bucket that holds Terraform state"
  value       = aws_s3_bucket.terraform_state.id
}

output "s3_bucket_arn" {
  description = "ARN of the S3 bucket that holds Terraform state"
  value       = aws_s3_bucket.terraform_state.arn
}

output "region" {
  description = "Region the state bucket lives in"
  value       = local.region
}
