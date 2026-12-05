# Keeping the old UI (rollback guide)

The redesign ("Logo teal & amber", `design_spec.md` v2) is built so the old look can be brought back at any time without losing later fixes.

## Frozen references

| What | Name | Commit |
|---|---|---|
| Tag on the tested 1.2.0 UI | `ui-legacy-v1.2.0` | `5dab3c6` |
| Branch with the old UI | `ui/legacy` | `5dab3c6` (never gets redesign commits) |
| Redesign work | `feat/redesign` | branched from `main` at `5dab3c6` |

## Current branch heads (2026-12-05)

| Repo | Ref | Commit |
|---|---|---|
| ezbiz | `main` | `5dab3c6` |
| ezbiz | `ui/legacy` | `5dab3c6` |
| ezbiz | tag `ui-legacy-v1.2.0` | `5dab3c6` |
| ezbiz | `feat/redesign` | `60ad1a5` (code; this file is updated in the commit after it) |
| backend | `main` | `86564e6` (`/insights` merged in `696eb61`) |

The review APKs (`review_builds/ezbiz-1.3.0-redesign-arm64.apk` and `-armv7.apk`) were built from `60ad1a5`.

`feat/redesign` is NOT merged into `main` yet. It is waiting for owner approval.

## Rules while the redesign is in progress

- Redesign commits on `feat/redesign` change **UI only**: no money logic, API calls, request/response handling, module gating, printing bytes, receipt layout, `device_id_v1`, app id or signing.
- A real bug found during the redesign is fixed on `main` first (with a test), then `main` is merged into `feat/redesign`. That way undoing the redesign never undoes a fix.
- A fix that an old-UI build needs can be cherry-picked onto `ui/legacy`.

## Merging the redesign (when it is approved)

On `main`, as **one merge commit**:

```
git checkout main
git merge --no-ff feat/redesign
```

Record the merge commit here:

| Merge commit | Date | Version |
|---|---|---|
| _(not merged yet)_ | | |

## Bringing the old UI back

On `main` (keeps every fix made after the merge):

```
git revert -m 1 <merge-hash>
```

Then run `flutter test`, the E2E suite (`.\backend\scripts\e2e-run.ps1`) and build the APK as usual.

## Bringing the redesign back again

Revert the revert commit:

```
git revert <revert-commit-hash>
```

## Backend

The `/insights` endpoint (stage 5) is new and additive; it stays in place harmlessly if the old UI returns.
