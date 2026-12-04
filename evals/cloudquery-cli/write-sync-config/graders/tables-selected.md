---
type: regex
target: last_message
pattern: "aws_s3_buckets[\\s\\S]*aws_ec2_instances|aws_ec2_instances[\\s\\S]*aws_s3_buckets"
match: contains
weight: 1
---
