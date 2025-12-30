import os

class TerraformGenerator:
    def __init__(self, provider="aws", region="us-east-1"):
        self.provider = provider
        self.region = region
        self.resources = []

    def add_resource(self, type, name, config):
        self.resources.append({
            'type': type,
            'name': name,
            'config': config
        })

    def generate(self):
        print(f"--- Generating Terraform for {self.provider} ({self.region}) ---")
        
        tf_code = []
        
        # Provider Block
        tf_code.append(f'provider "{self.provider}" {{')
        tf_code.append(f'  region = "{self.region}"')
        tf_code.append('}\n')
        
        # Resources
        for res in self.resources:
            tf_code.append(f'resource "{res["type"]}" "{res["name"]}" {{')
            for key, value in res['config'].items():
                if isinstance(value, int) or isinstance(value, bool):
                    tf_code.append(f'  {key} = {value}')
                else:
                    tf_code.append(f'  {key} = "{value}"')
            tf_code.append('}\n')
            
        return "\n".join(tf_code)

def main():
    # Simulate a user defining infrastructure
    gen = TerraformGenerator(provider="aws", region="us-west-2")
    
    # Add EC2 Instance
    gen.add_resource("aws_instance", "web_server", {
        "ami": "ami-0c55b159cbfafe1f0",
        "instance_type": "t2.micro",
        "tags": "WebServer"
    })
    
    # Add S3 Bucket
    gen.add_resource("aws_s3_bucket", "data_bucket", {
        "bucket": "my-unique-bucket-name-123",
        "acl": "private"
    })
    
    # Generate Code
    code = gen.generate()
    
    print("Generated 'main.tf':\n")
    print(code)
    
    # Validate (Simulated)
    print("\n[*] Running 'terraform validate'...")
    if "resource" in code and "provider" in code:
        print("✅ Configuration is valid.")
    else:
        print("❌ Configuration invalid.")

if __name__ == "__main__":
    main()
