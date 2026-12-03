# Theme color verification

The following SHA-256 values match the values captured before the login screen edits:

| File | SHA-256 |
| --- | --- |
| `apps/customer/lib/theme/palette.dart` | `cb3412f134a707531787efd5c459012816ecf038e4bf7bb7d1c11240aa797011` |
| `apps/customer/lib/theme/saha_theme.dart` | `99334b582042135ac943d92347ed42095865a377d308074f3538bf0251870611` |
| `packages/theme/tokens.json` | `12e74c9a43aecc2cb368699e5ab0e0d10b12eeca4ca763515e607ed3ec9a7041` |

`git diff -- apps/customer/lib/theme/palette.dart apps/customer/lib/theme/saha_theme.dart packages/theme/tokens.json` is empty. The SHA-256 checks also cover `tokens.json`, which is untracked in the current worktree and therefore does not appear in `git diff`.
