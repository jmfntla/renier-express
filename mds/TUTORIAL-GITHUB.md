# Renier Express Git and GitHub Tutorial

This tutorial is written for the Renier Express repo at `E:\repo\renier-express`.
It covers the Git commands you are most likely to need while working on the
backend, mobile app, Supabase SQL, Python scripts, docs, and PR workflow.

Use PowerShell from the repo root unless a command says otherwise:

```powershell
cd E:\repo\renier-express
```

## Mental Model

Git has three important local areas:

- Working tree: files you are editing right now.
- Staging area: the exact changes you plan to commit.
- Commit history: saved snapshots of the project.

GitHub adds the shared remote repo:

- `origin`: the GitHub copy of this repo.
- `main`: the stable integration branch.
- `feature/<area>`, `fix/<area>`, `docs/<area>`: focused work branches.

For Renier Express, the preferred flow is:

1. Start from latest `main`.
2. Create a focused branch.
3. Make changes.
4. Run relevant checks.
5. Commit.
6. Push.
7. Open a pull request into `main`.

## First-Time Setup

Check your Git identity:

```powershell
git config --global user.name
git config --global user.email
```

Set it if needed:

```powershell
git config --global user.name "Your Name"
git config --global user.email "your.email@example.com"
```

Check the remote:

```powershell
git remote -v
```

If the repo has no remote yet, add one after creating the empty GitHub repo:

```powershell
git remote add origin https://github.com/<your-username>/renier-express.git
```

If you cloned the repo from GitHub, the remote is usually already configured.

## Starting Work Each Day

Check where you are and whether files changed:

```powershell
git status --short --branch
```

Move to `main`:

```powershell
git switch main
```

Download the latest remote branch information:

```powershell
git fetch origin
```

Update local `main`:

```powershell
git pull origin main
```

Create a new branch:

```powershell
git switch -c feature/member-api-services
```

Use branch names that describe the work:

- `feature/supabase-rider-locations`
- `feature/admin-route-dashboard`
- `fix/booking-validation`
- `fix/pod-completion-status`
- `docs/git-tutorial`

## Checking Your Work

See changed files:

```powershell
git status
```

See a compact status:

```powershell
git status --short
```

See exact unstaged code changes:

```powershell
git diff
```

See staged changes:

```powershell
git diff --staged
```

See commit history:

```powershell
git log --oneline --graph --decorate --all
```

See who last changed a line:

```powershell
git blame backend/src/app.module.ts
```

## Staging Changes

Stage one file:

```powershell
git add backend/src/app.module.ts
```

Stage a folder:

```powershell
git add backend/src/repositories
```

Stage all current changes:

```powershell
git add .
```

Stage interactively when you only want part of a file:

```powershell
git add -p
```

Unstage a file without deleting your edits:

```powershell
git restore --staged backend/src/app.module.ts
```

Unstage everything:

```powershell
git restore --staged .
```

## Commit Basics

Commit staged changes:

```powershell
git commit -m "Add rider location repository"
```

Good Renier Express commit messages are specific:

- `Add Supabase rider location repository`
- `Fix booking validation for missing address`
- `Connect member login to API service`
- `Document Git workflow for contributors`

Avoid vague messages:

- `changes`
- `fix`
- `updates`
- `final`

Check what will be committed before committing:

```powershell
git diff --staged
```

## Repo-Specific Checks Before Committing

Run checks based on what changed.

Backend business logic:

```powershell
cd backend
npm run build
npm test -- --runInBand
```

Backend e2e/API behavior:

```powershell
cd backend
npm run test:e2e -- --runInBand
```

Mobile navigation, screens, or providers:

```powershell
cd mobile
flutter analyze
flutter test
```

Python optimization scripts:

```powershell
cd backend
npm test -- --runInBand
```

Docs-only changes usually do not need app tests, but still inspect the diff:

```powershell
git diff --staged
```

## Pushing to GitHub

First push for a new branch:

```powershell
git push -u origin feature/member-api-services
```

After the branch is tracking GitHub, later pushes can be shorter:

```powershell
git push
```

Push `main` only if your team allows direct pushes. The preferred flow is to
open a PR into `main` instead.

## Pull Requests

After pushing a branch, open a GitHub pull request from your branch into `main`.

PRs should include:

- Summary of what changed.
- Screenshots if UI changed.
- Test commands you ran.
- Known gaps or follow-up work.
- Supabase SQL notes if schema or RLS changed.

Example PR test notes:

```text
Tests:
- cd backend; npm run build
- cd backend; npm test -- --runInBand
```

## Keeping Your Branch Updated

While working, update your branch with the latest `main`.

First save or commit your current work. Then:

```powershell
git fetch origin
git switch main
git pull origin main
git switch feature/member-api-services
git merge main
```

If conflicts happen, resolve them, then:

```powershell
git status
git add <resolved-file>
git commit
```

Alternative if your team prefers a linear history:

```powershell
git fetch origin
git rebase origin/main
```

Use `merge` if you are unsure. Use `rebase` only when you understand that it
rewrites your local branch history.

## Handling Merge Conflicts

A conflict means Git could not safely combine two edits.

Check conflicted files:

```powershell
git status
```

Open each file and look for conflict markers:

```text
<<<<<<< HEAD
your branch version
=======
incoming version
>>>>>>> main
```

Edit the file so only the correct final code remains. Remove all conflict
markers. Then:

```powershell
git add <resolved-file>
git status
```

If you were merging:

```powershell
git commit
```

If you were rebasing:

```powershell
git rebase --continue
```

Abort a merge if you want to go back to the pre-merge state:

```powershell
git merge --abort
```

Abort a rebase:

```powershell
git rebase --abort
```

## Stashing Work Temporarily

Use stash when you need to switch branches but are not ready to commit.

Save tracked file edits:

```powershell
git stash push -m "WIP member API service"
```

Include untracked files too:

```powershell
git stash push -u -m "WIP mobile login screen"
```

List stashes:

```powershell
git stash list
```

Apply the latest stash and keep it in the stash list:

```powershell
git stash apply
```

Apply the latest stash and remove it from the stash list:

```powershell
git stash pop
```

Apply a specific stash:

```powershell
git stash apply stash@{1}
```

Delete a stash after you no longer need it:

```powershell
git stash drop stash@{1}
```

## Undoing Safely

Discard edits in one file:

```powershell
git restore backend/src/app.module.ts
```

Discard all unstaged edits:

```powershell
git restore .
```

Be careful: `git restore` deletes uncommitted changes in the selected files.

Unstage a file but keep edits:

```powershell
git restore --staged backend/src/app.module.ts
```

Undo the last local commit but keep changes staged:

```powershell
git reset --soft HEAD~1
```

Undo the last local commit and keep changes unstaged:

```powershell
git reset HEAD~1
```

Do not use `git reset --hard` unless you are completely sure you want to erase
local work.

Undo a commit that has already been pushed by creating a new reversing commit:

```powershell
git revert <commit-sha>
```

This is safer for shared branches than rewriting history.

## Amending a Commit

If you forgot a small change before pushing:

```powershell
git add <file>
git commit --amend
```

If you only want to change the commit message:

```powershell
git commit --amend -m "Better commit message"
```

Avoid amending commits after pushing unless your team agrees, because it
rewrites branch history.

## Switching Branches

List branches:

```powershell
git branch
```

List local and remote branches:

```powershell
git branch -a
```

Switch to an existing branch:

```powershell
git switch fix/booking-validation
```

Create and switch to a new branch:

```powershell
git switch -c docs/git-tutorial
```

Delete a local branch after it has been merged:

```powershell
git branch -d feature/member-api-services
```

Force-delete a local branch only when you are sure it is not needed:

```powershell
git branch -D feature/member-api-services
```

Delete a remote branch:

```powershell
git push origin --delete feature/member-api-services
```

## Working With Existing Remote Branches

Download branch info:

```powershell
git fetch origin
```

Create a local branch tracking a remote branch:

```powershell
git switch --track origin/feature/member-api-services
```

If the local branch already exists:

```powershell
git switch feature/member-api-services
git pull
```

## Comparing Branches

See commits on your branch that are not in `main`:

```powershell
git log main..HEAD --oneline
```

See files changed compared with `main`:

```powershell
git diff --name-only main...HEAD
```

See the full diff compared with `main`:

```powershell
git diff main...HEAD
```

## Renier Express File Rules

Do commit:

- Backend source under `backend/src/`.
- Supabase SQL under `backend/supabase/`.
- Python scripts under `backend/python/`.
- Flutter source under `mobile/lib/`.
- Tests under `backend/test/`, `backend/src/**/*.spec.ts`, and `mobile/test/`.
- Project docs, including `Context Files/`.

Do not commit:

- `backend/.env`
- `mobile/.env`
- `backend/node_modules/`
- Flutter build output.
- Temporary logs unless the team intentionally wants them.
- Secrets, API keys, Supabase service-role keys, or personal tokens.

If you accidentally staged a secret:

```powershell
git restore --staged backend/.env
```

If you accidentally committed a secret, stop and rotate the secret. Removing it
in a later commit is not enough because it remains in Git history.

## Common Renier Express Scenarios

### Add a Backend Feature

```powershell
git switch main
git pull origin main
git switch -c feature/supabase-rider-locations

# edit backend files

cd backend
npm run build
npm test -- --runInBand

cd ..
git status
git add backend/src backend/supabase
git commit -m "Add Supabase rider location repository"
git push -u origin feature/supabase-rider-locations
```

### Fix a Booking Bug

```powershell
git switch main
git pull origin main
git switch -c fix/booking-validation

# edit booking validation code and tests

cd backend
npm test -- --runInBand

cd ..
git add backend/src
git commit -m "Fix booking validation for missing address"
git push -u origin fix/booking-validation
```

### Add or Update Mobile Screens

```powershell
git switch main
git pull origin main
git switch -c feature/rider-route-screen

# edit mobile/lib files

cd mobile
flutter analyze
flutter test

cd ..
git add mobile/lib mobile/test
git commit -m "Add rider route screen shell"
git push -u origin feature/rider-route-screen
```

### Update Docs Only

```powershell
git switch main
git pull origin main
git switch -c docs/git-tutorial

# edit markdown files

git diff
git add TUTORIAL-GITHUB.md
git commit -m "Document Git workflow"
git push -u origin docs/git-tutorial
```

### Work on Supabase Schema or RLS

```powershell
git switch main
git pull origin main
git switch -c feature/supabase-device-tokens

# edit backend/supabase/schema.sql, rls.sql, and repository code

cd backend
npm run build
npm test -- --runInBand

cd ..
git add backend/supabase backend/src
git commit -m "Add Supabase device token persistence"
git push -u origin feature/supabase-device-tokens
```

In the PR, mention whether SQL was applied locally, to a shared Supabase
project, or not yet applied.

### Save Work Before Trying Something Risky

```powershell
git status
git add .
git commit -m "WIP before route optimization refactor"
```

If you do not want a WIP commit:

```powershell
git stash push -u -m "WIP before route optimization refactor"
```

### Pull Someone Else's PR Branch

```powershell
git fetch origin
git switch --track origin/feature/their-branch-name
```

Run the relevant checks, then switch back:

```powershell
git switch main
```

### You Committed on the Wrong Branch

If the commit should become its own branch:

```powershell
git branch feature/correct-branch
git switch feature/correct-branch
```

Then move the original branch back one commit only if that commit was not pushed:

```powershell
git switch wrong-branch
git reset HEAD~1
```

If the wrong branch was already pushed, prefer `git revert <commit-sha>` or ask
the team before rewriting history.

### You Need One Commit From Another Branch

Use cherry-pick:

```powershell
git switch feature/current-work
git cherry-pick <commit-sha>
```

If conflicts happen, resolve files, then:

```powershell
git add <resolved-file>
git cherry-pick --continue
```

Abort if needed:

```powershell
git cherry-pick --abort
```

## Useful Inspection Commands

Show details for one commit:

```powershell
git show <commit-sha>
```

Show changed file names in one commit:

```powershell
git show --name-only <commit-sha>
```

Search commit messages:

```powershell
git log --oneline --grep "booking"
```

Search history for changes to a file:

```powershell
git log --follow -- backend/src/app.module.ts
```

Find commits that touched a string:

```powershell
git log -S "USE_IN_MEMORY_STORE" -- backend
```

## Recommended Aliases

Aliases are optional, but these make daily work faster:

```powershell
git config --global alias.st "status --short --branch"
git config --global alias.lg "log --oneline --graph --decorate --all"
git config --global alias.sw "switch"
git config --global alias.co "checkout"
```

Then you can run:

```powershell
git st
git lg
git sw main
```

## Quick Recovery Guide

Use these when something feels messy:

- "I need to know what changed": `git status` then `git diff`.
- "I staged too much": `git restore --staged .`.
- "I edited a file and want to discard it": `git restore <file>`.
- "I need to pause and switch branches": `git stash push -u -m "WIP note"`.
- "I committed but forgot a file": `git add <file>` then `git commit --amend`.
- "I pushed a bad commit": `git revert <commit-sha>`.
- "I got conflicts": `git status`, fix markers, `git add`, then continue merge/rebase.
- "I am unsure": stop before `reset --hard`, force-push, or deleting branches.

## Commands To Treat Carefully

These can erase or rewrite work:

```powershell
git reset --hard
git clean -fd
git push --force
git branch -D <branch>
```

Use them only when you understand the impact. In shared Renier Express work,
prefer safer commands like `git revert`, `git restore --staged`, and `git stash`.

