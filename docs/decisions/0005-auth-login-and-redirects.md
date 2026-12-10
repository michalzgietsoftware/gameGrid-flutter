# 0005 Login rules and unauthenticated redirects

**Date:** 2026-12-06 | **Decided by:** owner | **Specs:** S11, S12, S13, S14, S15, S16

## Decision

No minimum password length on login (legacy short passwords must still work); a minimum length applies only on register, change password and reset password. Unauthenticated users are sent to `/login?redirect=<safe in-app path>`.

## Reasoning

Locking out legacy accounts is worse than a weak-password check at login time. The redirect parameter is an open-redirect risk, so only same-app absolute paths are accepted (see S11 and S12 acceptance criteria and tests).

## Consequences

S11 and S12 are Approved and carry the open-redirect criteria and tests (`safeRedirectPath` pure function).
