# Wave of fixes

Use this when findings have been collected into one plan document (for example
`docs/assessment/QA-FIX-PLAN-2026-09-08.md`).

Before using it, make sure the plan groups fixes by the module or file that
will change, not by severity, so a later fix does not rework an earlier one.
Run one session per wave.

```
Open <plan document>.

Read <wave N> of the fixes needed and think of the best way to fix them. Fully
read the relevant files and the logic around them before changing anything.

Plan, then implement. You may use background agents to work in parallel.

If any fix in this wave needs an action from me (a secret, a console setting,
a product decision), tell me before you start.

Commit to <branch>, one descriptive commit per fix or per group of related
fixes, containing only this wave's changes. Do not push until I say so.
```

## Follow-ups, in this order

1. `verify if the fixes made actually addressed the problems`
2. `push the commits to <branch>`
3. After the last wave: `open the PR`
