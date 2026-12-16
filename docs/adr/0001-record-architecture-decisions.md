# ADR-0001: Record architecture decisions

- Status: Accepted
- Date: 2026-12-16

## Context
The reboot makes many decisions up front (language, protocol, sources, auth, hosting, client), and the project has stalled twice before (2008–16, 2016–17). Future contributors, human or agent, need the *why*.

## Decision
Use lightweight ADRs in `docs/adr/NNNN-title.md`, with sections Status, Date, Context, Decision, Consequences and Sources. Statuses are Proposed, Accepted, Superseded by ADR-NNNN, or Rejected. "Accepted (user)" marks a decision the project owner made explicitly. An ADR is never edited in substance after acceptance; a new ADR supersedes it.

## Consequences
- Cards that hinge on an unresolved ADR carry the `needs-decision` tag.
- `docs/architecture.md` keeps an index table.
