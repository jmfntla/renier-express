# Mobile release

Publishes a new APK. The mechanics are in
[../APK-DISTRIBUTION.md](../APK-DISTRIBUTION.md).

```
Trigger a new mobile release from current main.

1. Check that main's CI is green, including the access-control drift job. If
   it is not, stop and tell me what is failing.
2. If this release depends on new backend endpoints, confirm they are live on
   staging first.
3. In a worktree, bump the version name in mobile/pubspec.yaml on a branch
   named chore/mobile-v<X.Y.Z> and open the PR.
4. List the changes since the last mobile-v tag.
5. Wait for me to say "merge and tag".
6. After I do: merge, tag the merge commit mobile-v<X.Y.Z>, push the tag, and
   watch the Release Mobile APK run.
7. Confirm the download page shows the new version. It caches for 5 minutes.

If the build fails, do not delete or move the tag. Fix the cause and bump the
version again.
```

## The approval

`Yes, merge and tag`
