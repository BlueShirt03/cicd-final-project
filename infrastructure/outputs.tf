output "staging_service_id" {
  description = "Render staging web service ID"
  value       = render_web_service.staging.id
}

output "staging_url" {
  description = "Public URL of the staging environment"
  value       = render_web_service.staging.url
}