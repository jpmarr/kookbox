# ADR-0015: Host the kookbox.direct name service on AWS Lambda, defined in CloudFormation

- Status: Accepted (user, 2026-12-20)
- Date: 2026-12-20

## Context
Built-in https needs a name service that every install can reach: it hands out `<label>.kookbox.direct` names, publishes private-IP A records, and writes the ACME TXT records. The [spike](../spikes/https-name-service.md) proved the design. Traffic is tiny: a registration per install, an A update on start or when the IP changes, and two TXT changes per renewal.

## Decision
- **Runtime:** a Go Lambda (`services/namesvc`, its own module) with a DynamoDB table, behind CloudFront at `https://api.kookbox.direct`. CloudFront gives the stable hostname that kookbox defaults to, and a 60 s origin timeout for the Route 53 INSYNC wait. The function URL only answers requests carrying CloudFront's origin header.
- **IaC:** CloudFormation (`services/namesvc/template.yaml`), deployed with `make namesvc-deploy` using the `default` AWS profile, in the account that holds the `kookbox.direct` zone (us-east-1).
- **Limits:** 10 registrations per source IP (IPv6: per /64) per day; names unused for 90 days are removed by a daily sweep; zone SOA TTL and minimum 60 s.
- **Abuse contact:** `abuse@kookbox.direct`. **Privacy:** the line in `docs/guides/https.md`; source IPs are kept only in rate-limit items that expire after two days.
- **Deferred:** the Public Suffix List entry and a 2+ year domain renewal. Until then Let's Encrypt allows 50 new certificates a week across `kookbox.direct`.

## Consequences
- About $1/month. No server to patch.
- kookbox turns built-in https on by default (`KOOKBOX_NAME_SERVICE=off` disables it); test scripts set it off.
