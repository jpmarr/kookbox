# ADR-0015: Host the kookbox.direct name service on AWS Lambda, defined in CloudFormation

- Status: Accepted (user, 2026-12-20)
- Date: 2026-12-20

## Context
Built-in https needs a name service that every install can reach: it hands out `<label>.kookbox.direct` names, publishes private-IP A records, and writes the ACME TXT records. The [spike](../spikes/https-name-service.md) proved the design. Traffic is tiny: a registration per install, an A update on start or when the IP changes, and two TXT changes per renewal.

## Decision
- **Runtime:** a Go Lambda (`services/namesvc`, its own module) with a DynamoDB table, behind CloudFront at `https://api.kookbox.direct`. CloudFront gives the stable hostname that kookbox defaults to, and a 60 s origin timeout for the Route 53 INSYNC wait. The function URL uses IAM auth and only CloudFront can call it, through Origin Access Control. Because CloudFront signs requests with SigV4 and so replaces `Authorization`, installs send their credential in `Kookbox-Name-Auth` and the body's SHA-256 in `X-Amz-Content-Sha256`.
- **IaC:** CloudFormation (`services/namesvc/template.yaml`), deployed with `make namesvc-deploy` using the `default` AWS profile, in the account that holds the `kookbox.direct` zone (us-east-1). The zone ID is looked up by name, so moving accounts is a redeploy. The template also sets a CAA record (Let's Encrypt and Amazon only) and a $10/month budget alert on the `app=kookbox-namesvc` tag.
- **Limits:** 10 registrations per source IP (IPv6: per /56) per day and 50 in total per day; 100 writes per name per day; A updates that don't change the IP skip Route 53; ACME TXT values must be a 43-character DNS-01 digest; the Lambda is capped at 10 concurrent executions; its role can only change A/TXT records on install names. A daily sweep, driven by what the zone holds, removes names unused for 90 days, orphaned records and challenge TXT records older than an hour. Zone SOA TTL and minimum are 60 s.
- **Abuse contact:** `abuse@kookbox.direct`. **Privacy:** the line in `docs/guides/https.md`; source IPs are kept only in rate-limit items that expire after two days.
- **Deferred:** the Public Suffix List entry. The domain was paid for 3 years at registration, so the PSL's more-than-2-years rule is already met. Until the entry is accepted, Let's Encrypt allows 50 new certificates a week across `kookbox.direct`.

## Consequences
- About $1/month. No server to patch.
- kookbox turns built-in https on by default (`KOOKBOX_NAME_SERVICE=off` disables it); test scripts set it off.
