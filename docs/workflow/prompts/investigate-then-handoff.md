# Investigate, then hand off

Run this in a throwaway session. It confirms the behaviour, finds the cause,
and outputs one self-contained implementation prompt for a different session.
It edits nothing.

Fill in `# INPUT`. A tester note, a test case, a log excerpt or screenshots are
all fine as they are. Remove "Ask me for implementation preferences" if there
is nothing to decide.

```
# ROLE
Investigate, then write an implementation prompt for a different agent. You do
not implement anything and you do not edit any file. Ask me for implementation
preferences.

Stop investigating once you can name the cause and the files to change. Don't
map the codebase. Don't run the full test suite.

# INPUT
DEFECT - what I saw, where, what I expected. Error text verbatim:
<paste the note, test case, log or screenshots>

Must not change: <constraints, or "nothing known">

# INVESTIGATE
- Confirm the behavior. Capture status codes and error strings verbatim.
- Find the cause, or what already exists to extend. Say if it's half-built.
- Identify the direct consumers of what you'd change, with `file:line`. If it
  touches a state machine, status table, permission matrix, or generated file,
  find everything that reads it.
- Note any check, drift test, or generated artifact that will fail, and the
  correct response to it.
- Find this area's verify command from the repo.
- Flag anything I said that's wrong.

# OUTPUT
Emit exactly one fenced block containing the implementation prompt, then stop.
Nothing after it except one line: its character count, and the single thing I
should sanity-check before handing it off.

Rules for that prompt:
- Under 32000 characters, hard limit. Aim for 3000.
- It stands alone. A cold agent with the repo and no access to this
  conversation must be able to execute it. Never write "as discussed" or
  "the file we looked at".
- Point, don't paste: `backend/src/x.ts:251`, not the function body. Anything
  the agent can obtain by opening a file must not be in the prompt - no source
  quotes, no file contents, no diffs, no recaps of what existing functions do.
- Repo-relative paths, verbatim error strings, no invented paths.

It must contain, in this order:
1. What's wrong / what to build - one paragraph, impact first.
2. Observed behavior, verbatim: the exact commands, exact status codes, exact
   error strings. You are the only source for this; it is not in the source.
3. Cause, stated as a conclusion, with `file:line` to look at.
4. What to change, then an explicit out-of-scope list.
5. Decisions - ones you already made and why; open ones with options and your
   recommendation. Mark anything that needs a human answer before starting.
6. Consumers that must not break, with `file:line`.
7. Checks that will fail, and the correct response to each - never work around
   a check that is doing its job.
8. Tests to add: spec file, plus case names and the invariant each protects -
   not test code. Require that each new test is shown to fail without the fix.
9. Verify: the exact commands, in order.
10. UNVERIFIED: anything you did not confirm by reading or running. Tell the
    agent to treat these as claims and check them before building on them.
11. This closing block, verbatim:

    Follow the working rules in AGENTS.md. Express new rules as named
    predicates with a comment explaining the reasoning, not inline conditions.
    Re-run `git status` before starting; any tree state described above may be
    stale. Do not revert, stash, or bundle anyone else's uncommitted work.
    Finish the whole scope, or say exactly what you left and why. Then commit
    and push to its own branch named <feature|fix>/<area>, containing only this
    task's changes - if unrelated work is interleaved in the same files,
    isolate yours in a scratch worktree rather than bundling it. Re-run the
    verification above on that clean branch before pushing, and leave my
    working tree as you found it. No PR unless I ask. Report what you verified
    and how, what you did not do and why, pre-existing problems you left alone,
    and whether any lint errors are yours or were already there.

# DON'T
No code beyond a one-line sketch. No paraphrased errors. No padding - a short
prompt that is fully verified beats a long one that is half guesswork.
```

## After it answers

- Check the one thing it tells you to sanity-check.
- Paste the fenced prompt into a new session as-is.
- When the new session reports back, ask for the PR: `open the PR`.
