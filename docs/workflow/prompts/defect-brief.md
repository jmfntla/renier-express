# Defect brief (direct implementation)

Use this when the cause is already known, for example from a QA run or a
staging log. One brief becomes one session, one branch and one PR.

Every claim in the brief should be something that was observed: the exact
request, the exact response, the counts. The session will trust it.

```
<One-sentence statement of the defect, impact first.>

Reproduced against <environment> on <date>: <exact request, exact response,
counts>.

Root cause is in <file:line>: <short description>.
<Where the correct rule already exists in the codebase, if it does.>

Impact: <who is hurt and how>.

What to do:
1. <the change>
2. <any decision to make deliberately, and write into a comment>
3. <tests: which spec file, which cases. Each must fail without the fix>

Out of scope: <what not to touch>.

Verify with: <exact command>. Baseline: <known pre-existing failures, or none>.

Follow the working rules in AGENTS.md. Re-run `git status` before starting. Do
not revert, stash, or bundle anyone else's uncommitted work. Commit and push to
its own branch named fix/<area>, containing only this task's changes. No PR
unless I ask. Report what you verified and how, and what you did not do.
```

## Useful follow-ups

- `can you find any adjacent or similar bugs to this one?`
- `open the PR`
