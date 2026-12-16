# ADR-0013: Quota policy details

- Status: Accepted (self-approved under Autonomous mode after a Codex review, 2026-12-16)
- Date: 2026-12-16
- Supplements: [ADR-0011](0011-quota-policy.md)

## Context
ADR-0011 fixes the quota policy semantics but leaves several details open: how day sets rank against each other, where windows end, how clock changes behave, which commands are charged, and how a policy reaches a client.

## Decision
- **Resolution** follows ADR-0011 literally: membership → role → room default → deny.
  - The first level that has a policy for the permission decides. A policy with no rule matching now denies.
  - Every room is seeded with an always-allow default for `request_track`, `request_album`, `vote` and `skip`, so nothing changes until an admin sets a policy.
- **Specificity:**
  1. Day category: a single day, then any other set (a range or list), then exactly Mon–Fri or Sat–Sun, then every day.
  2. Then fewer days.
  3. Then the narrower nominal window.
  4. Then the earlier rule.
- **Windows** are `[from, to)` in wall-clock minutes, with an end of 24:00 allowed. An end at or before the start runs past midnight. Such a window belongs to the days it starts on.
  - The legacy parser keeps legacy's inclusive end minute: `17:30` ends at 17:31.
  - Legacy compared the effect with `allowed`, so a bare `allow` denied. Both spellings now allow.
- **Clock changes:** boundaries are wall-clock times in the room's IANA zone.
  - A time skipped by a change resolves to the change itself.
  - A repeated time resolves to its first occurrence.
  - Quota windows are real elapsed time.
- **Quota:**
  - A use is charged only when the rule governing it has a quota. Every charged use in the current rule's window counts.
  - A command is charged once, when it takes effect:
    - a request (one charge per album);
    - starting a poll (joining one is free);
    - starting a skip.
  - Automatic removals are never charged. Uses are kept for 24 hours, the longest window.
- **Errors:** a time-closed or exhausted policy answers `QUOTA` with the first instant a retry would succeed. `DENIED` stays for missing permissions.
- **Delivery:** clients that ask for it on `JoinRoom` get a `PolicyWindow` holding the complete map of their four windows.
  - It is sent after every snapshot or resume, after their own charged commands, when a policy, membership or time zone changes, and at the next reset or rule change.
  - It is per connection, has seq 0, and is never replayed.

## Consequences
- Rooms behave as before until a policy is set, with no special case for owners. An owner who restricts themselves can still change the policy.
- Older clients never see the new event, so an upgraded server cannot trap them in a resync loop.
