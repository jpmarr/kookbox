# ADR-0011: Keep the time-sliced quota policy semantics, stored as structured data

- Status: Accepted (approved with the plan, 2026-12-16)
- Date: 2026-12-16

## Context
The legacy `Restrictions.cs` DSL (`days;hh:mm-hh:mm;allow|disallow[,count,windowMinutes]`, joined by `|`, most specific rule wins, sliding-window quota) worked well in practice. Real examples: `Mon-Fri;08:00-17:30;allow,2,60|;;disallow` and `Mon-Fri;08:00-16:30;allow,6,30|;;allow`. The client-side countdowns ("You can request in 12:34") were well loved.

## Decision
- **Model:** `Policy{rules: [{days, from, to, effect: allow|deny, quota?: {count, window}}]}`. Specificity is ranked by days first (a single day beats a range, which beats weekdays/weekends, which beats any day), then by the width of the time window. The quota is a sliding window over allowed uses.
- Policies attach per room to a role or a membership (user override), for each permission (`request`, `startVote`, `skip`…). Resolution order: membership → role → room default → deny.
- Stored as JSON. A parser accepts the **legacy string syntax** for import and for test fixtures. The admin UI edits it visually.
- The server evaluates it, then sends each connection a `PolicyWindow{remaining, resetsAt, nextChangeAt}` so the client counts down locally and re-asks only at boundaries.
- Time zone: the room's configured IANA time zone.

## Consequences
- The rules live as pure functions in `internal/rules`, with table tests ported from the legacy behaviour (including DST edge cases).
