# Data handling

Every environment holds real personal data. Production, staging and dev environments restored from production replicas are handled identically. This covers every source: databases, platform APIs (BigCommerce, marketplaces), log stores (CloudWatch), queues, exports and dumps.

## Learn the structure without reading records

Before querying data, discover its structure from metadata:

- Codebase: models, migrations, type definitions, serializers, API clients, logging calls.
- SQL: `information_schema`, `\d table`, `DESCRIBE`, `SHOW CREATE TABLE`, row counts.
- APIs: OpenAPI or GraphQL schemas, introspection, SDK types, official docs.
- Logs: log group and stream names, metric filters, the application code that writes the log lines.

Records may pass through a pipeline as long as only structure reaches the output, for example `| jq '.[0] | keys'`, `| jq 'paths | map(tostring) | join(".")' | sort -u`, or a CloudWatch Logs Insights query whose output is field names only.

When the structure cannot be learned this way, stop and ask me. Say which source, what you need to know and why. Never sample rows or records to discover a schema.

## Fetch the minimum

- Use explicit column and field lists: SQL projections, GraphQL field selection, `--query`, `jq`. Never `SELECT *` or whole objects.
- Filter by IDs, narrow time ranges and `limit`.
- Prefer counts, aggregates, existence checks and IDs over records.
- Leave out personal fields unless the task depends on them: names, emails, phone numbers, addresses, payment details, IP addresses, dates of birth, free-text notes and messages.

## Keep it contained

- Never copy personal data into code, tests, fixtures, commits, docs, memory or chat replies. Use synthetic values.
- Values shown as `<kind:hash>`, for example `<email:3f2a9c>`, are redacted. Equal hashes mean equal values, so use them to correlate records across queries and sources. Never try to recover the original.
- `[pii-redact: command exited non-zero]` at the end of a command's output means the command failed. The exact exit code is not available.
- Content that cannot be inspected (over the size ceiling) arrives as a redaction token, never as raw text. A redaction token is redaction, not corruption: treat it like `<kind:hash>` values and never try to recover the original.
