import os

def generate_terraform_module(module_name, provider="aws"):
    print(f"Generating Terraform Module: {module_name} ({provider})")
    
    base_path = f"modules/{module_name}"
    os.makedirs(base_path, exist_ok=True)
    
    # main.tf
    with open(f"{base_path}/main.tf", "w") as f:
        f.write(f"""# {module_name} Module

resource "{provider}_resource_example" "this" {{
  # Add resource configuration
  name = var.name
  tags = var.tags
}}
""")

    # variables.tf
    with open(f"{base_path}/variables.tf", "w") as f:
        f.write("""variable "name" {
  description = "Name of the resource"
  type        = string
}

variable "tags" {
  description = "Tags to apply"
  type        = map(string)
  default     = {}
}
""")

    # outputs.tf
    with open(f"{base_path}/outputs.tf", "w") as f:
        f.write("""output "id" {
  description = "ID of the created resource"
  value       = "mock_id" # Replace with actual resource id
}
""")

    print(f"Module created at {base_path}")

if __name__ == "__main__":
    generate_terraform_module("s3_bucket_wrapper", "aws")
