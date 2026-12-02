resource "render_web_service" "staging" {
  name              = "product-inventory-staging"
  plan              = var.service_plan
  region            = "oregon"
  health_check_path = "/health"

  runtime_source = {
    image = {
      image_url = var.image_url
      digest    = var.image_digest
    }
  }

  env_vars = {
    APP_ENV = {
      value = "staging"
    }

    APP_VERSION = {
      value = var.app_version
    }

    COMMIT_SHA = {
      value = var.image_tag
    }
  }
}