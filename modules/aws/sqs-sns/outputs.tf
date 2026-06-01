output "topic_arns" { value = { for k, v in aws_sns_topic.topics : k => v.arn } }
output "topic_ids"  { value = { for k, v in aws_sns_topic.topics : k => v.id } }

output "queue_arns" { value = { for k, v in aws_sqs_queue.queues : k => v.arn } }
output "queue_urls" { value = { for k, v in aws_sqs_queue.queues : k => v.id } }

output "dlq_arns"   { value = { for k, v in aws_sqs_queue.dlqs : k => v.arn } }
output "dlq_urls"   { value = { for k, v in aws_sqs_queue.dlqs : k => v.id } }
