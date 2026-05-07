# RENIER EXPRESS - NON-MEMBER TRACKING PAGE

**Status:** Deprecated / removed from current implementation baseline  
**Date Updated:** May 7, 2026

---

## Current Codebase Reality

This document is retained only as a historical design artifact.

It does **not** describe a feature that exists in the current codebase.

The current implementation baseline is:

- no buyer role
- no guest/public recipient role
- no public tracking web page
- no SMS tracking-link flow
- no browser-based non-member tracking experience

Current recipient handling in code:

- the platform supports only `admin`, `member`, and `rider`
- booking recipients can be stored as order fields
- the rider/member/admin app flows remain mobile-first
- notification persistence exists through backend notifications and optional FCM
- there is no implemented public URL tracking contract

---

## How To Use This File Now

Do not use this file as implementation guidance.

If future work reintroduces a public recipient-tracking experience, create a new spec from scratch based on the current codebase and product decision, instead of reviving the assumptions from this legacy file.
