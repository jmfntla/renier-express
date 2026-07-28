# Vibe-Coding Security & Production Checklist

A generic checklist of the pitfalls and overlooked details that most commonly
affect software that was "vibe-coded" (AI-generated with light human review).
Grouped so it can be used as a pre-launch audit checklist.

> **Headline finding (2025–2026 research):** roughly **40–62% of AI-generated
> code ships with at least one vulnerability**. When a security analysis swept a
> sample of vibe-coded apps, the single most common bug class was **missing
> rate-limiting / DoS controls**, followed by **authorization / IDOR** flaws and
> **secrets exposure**. See sources at the bottom.

---

## 1. Authentication & Authorization (biggest real-world breach source)

- [ ] **Object-level authorization (IDOR)** — every endpoint that takes an `:id`
  verifies the caller actually *owns* or may access that record, not merely that
  they are logged in. (`GET /api/orders/:id` must check ownership.)
- [ ] **Auth logic tested both ways** — "should allow" *and* "should deny" paths.
  Watch for inverted logic (unauth users getting access).
- [ ] **Row-Level Security / DB rules enabled** — Supabase RLS, Firebase rules,
  PostgREST policies. (Study: 88% of Supabase vibe apps had RLS off.)
- [ ] **Server-side enforcement** — hiding a UI element is not access control.
- [ ] **Strong password / session handling** — hashing (bcrypt/argon2), secure
  session or JWT with proper expiry and rotation.
- [ ] **Role/permission checks** on admin and privileged endpoints.

## 2. Secrets & Configuration

- [ ] **No secrets in frontend/client code** — API keys, tokens never shipped in
  the bundle or mobile app where dev tools / decompilation expose them.
- [ ] **No secrets in git history** — check history, not just the working tree.
- [ ] **`.env` files git-ignored** and not committed.
- [ ] **No default/weak signing secrets** (JWT, session, cookie secrets).
- [ ] **CORS not wildcard** on authenticated endpoints.
- [ ] **Least-privilege service keys** — don't ship the admin/service-role key.

## 3. Input Handling

- [ ] **Server-side validation** at every API boundary (not client-only).
- [ ] **Injection defenses** — parameterized queries (SQLi), output escaping (XSS).
- [ ] **SSRF protection** on any feature that fetches a user-supplied URL.
- [ ] **CSRF protection** on state-changing browser requests.
- [ ] **Safe deserialization** — no untrusted input into eval/deserialize → RCE.
- [ ] **File-upload validation** — type, size, storage location, no path traversal.

## 4. Rate-Limiting & Resource Abuse (the #1 measured bug class)

- [ ] **Rate limiting** on login, signup, password reset, OTP, and any expensive
  or AI-backed endpoint (brute force / credential stuffing / cost blowout).
- [ ] **Bounded pagination / queries** — no `SELECT *` returning entire tables.
- [ ] **Background jobs / queues** for heavy work instead of blocking requests.
- [ ] **Spend caps** on third-party & LLM APIs.
- [ ] **Request size limits / timeouts.**

## 5. Transport & Headers

- [ ] **HTTPS everywhere** + HSTS; HTTP → HTTPS redirect.
- [ ] **Security headers** — CSP, X-Content-Type-Options, X-Frame-Options /
  frame-ancestors, Referrer-Policy.
- [ ] **Secure cookies** — `HttpOnly`, `Secure`, `SameSite`.

## 6. Dependencies & Supply Chain

- [ ] **No hallucinated packages** — every dependency is real & correct
  ("slopsquatting" risk).
- [ ] **Dependency scanning in CI** (`npm audit`, Dependabot, etc.).
- [ ] **Pinned / lock-filed versions**; no unmaintained or deprecated libs.

## 7. Error Handling & Data Exposure

- [ ] **No leaky errors** — stack traces / SQL / internal paths never returned to
  clients. Proper status codes (400/401/403/404/500) with generic messages.
- [ ] **Debug mode off** in production.
- [ ] **No API over-fetching** — responses exclude password hashes, internal
  flags, and other users' PII.

## 8. Operational / "Day-2" Gaps (overlooked because "it works")

- [ ] **Automated backups enabled** *and* restore tested before real users.
- [ ] **Monitoring & error tracking** (e.g. Sentry) wired up.
- [ ] **Security/audit logging** for auth and sensitive actions.
- [ ] **Rollback / CI-CD** so a bad deploy can be reverted.
- [ ] **Health checks & alerting.**

## 9. Quieter, Non-Security Pitfalls

- [ ] **Understood code** — no "works but nobody knows why" logic in critical paths.
- [ ] **Consistent architecture** — patterns not re-decided per prompt; low duplication.
- [ ] **Tests & documentation** sufficient for onboarding and safe refactors.
- [ ] **Accessibility** (WCAG) — labels, focus, contrast, keyboard nav.
- [ ] **Compliance** — GDPR/HIPAA/SOC 2 data handling, consent, retention, PII minimization.
- [ ] **Scale testing** — no N+1 queries / oversized bundles that fail under load.

---

## Priority "do these first" (highest frequency × impact)

1. Enable RLS / DB auth rules.
2. Move every secret server-side.
3. Add per-endpoint ownership checks (IDOR).
4. Rate-limit auth + expensive/AI endpoints.
5. HTTPS + security headers.
6. Enable DB backups (and test restore).
7. Wire up error tracking.

---

## Sources

- [OX Security — 62% of AI-generated code ships with vulnerabilities](https://www.ox.security/blog/vibe-coding-security/)
- [SecurityWeek — Vibe-Coded Apps Riddled With Exploitable Security Flaws](https://www.securityweek.com/vibe-coded-apps-riddled-with-exploitable-security-flaws/)
- [What 434 AI-Generated Vulnerabilities Reveal (rate-limiting, IDOR, secrets)](https://cybersecuritynews.com/what-434-ai-generated-vulnerabilities-reveal-about-secure-software-development/)
- [Wiz Research — Risks in 20% of Vibe-Coded Apps](https://www.wiz.io/blog/common-security-risks-in-vibe-coded-apps)
- [Evil Martians — 4 most common security risks when vibe coding](https://evilmartians.com/chronicles/four-most-common-security-risks-when-vibe-coding-your-app)
- [Cloud Security Alliance — Credential sprawl & SDLC debt](https://labs.cloudsecurityalliance.org/research/csa-research-note-ai-generated-code-security-vibe-coding-202/)
- [Kaspersky — Security risks of vibe coding & LLM assistants](https://www.kaspersky.com/blog/vibe-coding-2025-risks/54584/)
- [Supabase — The Vibe Coding Master Checklist](https://supabase.com/blog/the-vibe-coding-master-checklist)
- [Vibe Coder — Production Readiness Checklist](https://blog.vibecoder.me/production-readiness-checklist-vibe-coded-apps)
- [Retool — The Risks of Vibe Coding](https://retool.com/blog/vibe-coding-risks)
