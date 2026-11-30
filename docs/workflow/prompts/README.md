# Prompt templates

Reusable prompts for working on this repository with a coding agent. Each file
holds one template in a fenced block: copy the block, fill in the `<...>`
placeholders, and paste it as the first message of a new session.

How they fit into the workflow is described in
[../ENGINEERING-WORKFLOW.md](../ENGINEERING-WORKFLOW.md).

| File | Use it when |
|---|---|
| [investigate-then-handoff.md](investigate-then-handoff.md) | You have a defect or a missing feature and do not know the cause. Produces an implementation prompt; changes nothing |
| [defect-brief.md](defect-brief.md) | You already know the cause and want it fixed directly |
| [fix-wave.md](fix-wave.md) | A plan document lists many fixes, split into waves |
| [orchestrate-plan.md](orchestrate-plan.md) | A plan has independent line items to hand to subagents |
| [release.md](release.md) | A new mobile version should be published |
| [deeper-not-bigger.md](deeper-not-bigger.md) | An open-ended design, audit or documentation task |

The usual chain for a defect:

1. `investigate-then-handoff.md` in a throwaway session.
2. Answer the decisions it raises, sanity-check the one thing it names.
3. Paste the prompt it produced into a fresh session.
4. Ask for the PR once the report looks right.

Keep these files ASCII and keep each template short. A template that grows
past what a session needs costs tokens on every use.
