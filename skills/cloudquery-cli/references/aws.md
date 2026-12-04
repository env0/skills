# AWS

Read this before you debug an AWS sync. The authoritative source is the integration's
own docs (`https://api.cloudquery.io/plugins/cloudquery/source/aws/versions/<version>/docs`);
this file carries only what cost a real run time.

## Credentials

The default credential chain, read-only permissions.

## Scope

`regions` in the nested `spec:` defaults to every region enabled on the account. A
us-east-1-only sync on one account found 1 of 4 EC2 key pairs and 3 of 9 KMS keys, with no
error to show for the rest. Narrow it deliberately, and say which regions your numbers
cover.

## Columns that are not there, and columns that are always empty

- `aws_iam_server_certificates` has no PEM column at all in `aws@v36.0.1` - 11 columns,
  none of them the certificate body. There is nothing to parse; the algorithm has to come
  from the provider API.
- `aws_ec2_key_pairs.public_key` is NULL for every row unless `DescribeKeyPairs` is called
  with `IncludePublicKey`. So `key_type` answers "is this key RSA" and nothing in the table
  answers "how many bits".

## A table can return zero rows with no error

`aws_kms_key_rotation_statuses` returned 0 rows from 9 parent keys and reported no error,
because `kms:GetKeyRotationStatus` does not apply to AWS-managed keys. Neither the summary
nor the metrics file flags it; the only signal is the parent/child row-count mismatch.
