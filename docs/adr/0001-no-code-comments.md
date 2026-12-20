# 1. No comments in code

## Status

Accepted, 2026-12-20. Applies to this repo and every service.

## Context

Coding agents work in these repos. Comments can be wrong or out of date, and agents can treat them as fact or write inaccurate ones.

## Decision

Code has no comments. Reasons for decisions are recorded in ADRs in the repo they affect. Functional directives and generated markers are not comments for this purpose.

## Consequences

- Names and tests have to make the code clear.
- Someone changing behaviour has to check `docs/adr` for the reason behind it.
