# 0009 Transactional email provider: NOT decided

**Date:** 2026-12-06 | **Decided by:** owner | **Specs:** S60, Backlog

## Decision

The SMTP/email provider and sender domain (SPF/DKIM/DMARC) are not decided and are a Backlog item. S60 stays Draft in v0.8.0 and sends mail through an `EmailTransport` interface with a dev implementation (Supabase local Inbucket), so the release is not blocked.

## Reasoning

Invitations can be developed and tested end to end locally. The production transport is a configuration choice made later.

## Consequences

Production release of S60 needs the Backlog item resolved; development does not.
