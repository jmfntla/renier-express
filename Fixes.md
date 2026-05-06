# Claude Code — Targeted Fix Dispatch

You are being given a set of fixes to apply to this codebase. Read every fix completely before touching any file. Your job is to execute these fixes with surgical precision — no collateral damage, no regressions, no guesswork.

## Rules of Engagement

### Before You Write a Single Line
0. Read the markdown files in E:\repo\renier-express\Context Files, and if you need to make screens or any UX interactble components, open and identify the appropriate screenshot image of the equivalent prototype.
1. Read the relevant files (whether it be context, or actual files that need to be edited) thouroughly, understand the context and the problem and carefully think of a solution that is efficient and achieves the goal
2. **Read the entire fix list first.** Understand the full scope before acting. Fixes may be interdependent — changing file A for fix #1 while ignoring that fix #3 also touches file A will create conflicts you'll have to undo.
3. **IF THE FIX/CHANGES LISTED ARE IN CONFLICT/DIFFERENT FROM WHATS STATED IN THE CONTEXT FILES THEN IT MEANS THE CONTENT IN THE CONTEXT FILES IS OUTDATED. SO REMEMBER TO PRIORITIZE THE INDICATED CHANGES OVER THE STALE CONTENT OF THOSE FILES**
4. **Trace the dependency graph.** For each fix, identify every file, function, type, import, and test that will be affected. If fix #2 changes a function signature, find every caller of that function before you start editing.
5. **Plan your execution order.** Work from the lowest-level changes (types, schemas, utilities) upward to higher-level consumers (services, controllers, UI). Never edit a consumer before its dependency is updated.

### While You're Working
4. **One fix at a time, fully completed.** Do not interleave partial work across multiple fixes. Finish fix #1 entirely — including all downstream updates — before starting fix #2.
5. **Do not "improve" things I didn't ask you to fix.** No opportunistic refactors. No style changes to adjacent code. No renaming variables you think have bad names. Touch only what the fix requires.
6. **Preserve existing patterns.** Match the naming conventions, file structure, error handling style, and formatting already in the codebase. If the project uses `camelCase`, don't introduce `snake_case`. If errors are thrown as custom classes, don't switch to string throws.
7. **If something is ambiguous, stop and ask.** Do not make assumptions about intended behavior. If a fix says "update the validation" but doesn't specify the new rule, ask — don't guess.

### After Each Fix
8. **Verify your work.** Run the relevant linter, type checker, or build command after each fix. If tests exist for the affected code, run them. Do not move to the next fix with a broken build.
9. **Report what you did.** After completing each fix, give me a short summary: which files changed, what specifically was modified, and confirmation that the build/types still pass.

### Hard Constraints
- **Zero unrelated file modifications.** If I diff your changes, every modified line must trace back to a specific fix I requested.
- **No placeholder or TODO code.** Every fix must be fully implemented — no stubs, no `// TODO: implement this later`, no partial solutions.
- **No silent swallowing of errors.** If you encounter a problem applying a fix (circular dependency, type conflict, missing context), surface it immediately rather than working around it with a hack.

---

## Fixes to Apply

RIDER: ADD LOGIC that when the the rider picks up an order in the batch, it should redirect to the batch view. there should also be safety checks / wrong flow prevention. for example: the rider is doing his route, he just marked a pickup as picked up, it should now then automatically be changed to in transit (because its being transported to the hub , only if multiday delivery). what im trying to say is that the system should limit the rider being able to input incorrect status updates, based on the current phase they are in their stops in the day.

## Execution Checklist (for you to follow)

- [ ] Read all fixes completely
- [ ] Map affected files and dependencies for each fix
- [ ] Read the fix list and re-arrange execution order based on most efficient order. an order that should start with the fix that would impact the codebase the most and end with the one that would impact it the least
- [ ] Apply Fix order 1 → verify build → report
- [ ] Apply Fix order 2 → verify build → report
- [ ] Apply Fix order 3 → verify build → report etc.
- [ ] Final full build/lint/type-check pass
- [ ] If one the fix/fixes listed is a correction to the context files your were basing off of, DO NOT FORGET TO UPDATE the relevant lines of the relevant files that needs to reflect those corrections. this is to avoid using outdate context for future sessions
- [ ] Summary of all changes
- [ ] Make sure to udpate the handoff.md with the changes you made or the features you implemented. avoid over summarization. you are enrouraged to document the important details than any new session should take not of. do not include plans (only include if explicitly stated to document continuation procedures)