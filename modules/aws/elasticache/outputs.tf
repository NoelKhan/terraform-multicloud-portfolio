output "security_group_id"  { value = aws_security_group.elasticache.id }
output "subnet_group_name"  { value = aws_elasticache_subnet_group.this.name }
output "parameter_group_name" { value = aws_elasticache_parameter_group.this.name }

# Redis outputs
output "redis_primary_endpoint" {
  value = var.engine == "redis" ? (
    var.cluster_mode_enabled
      ? aws_elasticache_replication_group.redis[0].configuration_endpoint_address
      : aws_elasticache_replication_group.redis[0].primary_endpoint_address
  ) : null
  description = "Primary endpoint (or configuration endpoint in cluster mode)"
}

output "redis_reader_endpoint" {
  value       = var.engine == "redis" && !var.cluster_mode_enabled ? aws_elasticache_replication_group.redis[0].reader_endpoint_address : null
  description = "Reader endpoint for read-replica connections"
}

output "redis_port" {
  value = var.engine == "redis" ? 6379 : null
}

output "redis_replication_group_id" {
  value = var.engine == "redis" ? aws_elasticache_replication_group.redis[0].id : null
}

# Memcached outputs
output "memcached_cluster_address" {
  value = var.engine == "memcached" ? aws_elasticache_cluster.memcached[0].cluster_address : null
}

output "memcached_port" {
  value = var.engine == "memcached" ? 11211 : null
}
