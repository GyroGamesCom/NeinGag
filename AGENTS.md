# AGENTS.md

## Git identity — mandatory

Commits to this repository must **only** use:

- **Name:** `GyroGamesCom`
- **Email:** `341072947+GyroGamesCom@users.noreply.github.com`

**Never** use `AppendinoCom` / `Randy` for this project — not as author, not as
committer, not via `--author`, `GIT_AUTHOR_*` / `GIT_COMMITTER_*`, or any tool
setting. The repository-local config is already correct:

```bash
git config user.name   # GyroGamesCom
git config user.email  # 341072947+GyroGamesCom@users.noreply.github.com
```

Do not change it. Hooks in `githooks/` (enabled via `core.hooksPath`) block any
commit or push whose author/committer is not `GyroGamesCom`. In a fresh clone,
enable them once with:

```bash
git config core.hooksPath githooks
```

Do not bypass them with `--no-verify`.

After committing, verify:

```bash
git log -1 --format='%an <%ae> | %cn <%ce>'
```

If a wrong identity ever slips into a local commit, rewrite it before pushing.

## Project

NeinGag — a minimal, ad-free 9GAG feed client for Android and iOS, rebuilt as a
Flutter app. See `README.md` and `app/README.md`.
