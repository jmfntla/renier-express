# Orchestrate a plan with subagents

Use this for whole-app passes and for plans whose line items can be built
independently. The session you paste this into is the lead: it delegates,
checks and integrates.

Choose the workers per task. What has worked: Codex CLI for bulk
implementation, Claude subagents for investigation and checking.

```
Go through <plan file or pasted plan>. Orchestrate the implementation of its
line items.

Before anything else, check the latest version of the codebase (local vs
remote) and start from current main, in a worktree.

Workers:
- implementation: <Codex CLI subagents / Claude subagents, model>
- investigation and checks: <Claude subagents, model>
- at most <N> running at once

Rules:
- Each worker gets its own worktree and a brief that stands alone. Two workers
  never edit the same files.
- Hold worker output to a strict standard. Verify each result against the
  plan, not against the worker's own report, and run the regression suite
  yourself.
- Monitor the workers. If one stalls, runs slow or drifts from its task,
  correct or replace it. Do not wait on it silently.
- Behavior must stay the same unless a line item says otherwise.
- Refine my requirements and ask me when a decision is mine to make.
- If usage limits are close, pick a stop point, stop the workers safely and
  write a handoff prompt here.

When done: document what was out of scope and what is still left, commit to
<branch>, and wait for me before pushing or opening a PR.
```

## Follow-ups

- `what work is still left?`
- `push and open the PR` then `turn on Auto-fix`
