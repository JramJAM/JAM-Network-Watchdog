# JAM Network Watchdog

Work in this checkout. Do not import files or history from other Watchdog projects.
**JramJAM/JAM-Network-Watchdog is public.** The owner authorizes automatic
GitHub sync for completed Codex tasks in this project. Fetch before each task
and fast-forward when safe. After validation and privacy review, commit locally
and push the reviewed work to `origin/main` without another prompt, unless
the owner requests local-only work. Never publish private data.

This permission covers only reviewed, tested work on this project's `main`.
Keep unfinished checkpoints, unrelated edits, manual commits and work marked
local-only off GitHub. Stop if the outgoing history includes any of those.
Do not publish other branches, tags or releases through automatic sync.
Never merge or publish history from another repository.

Always keep `README.md` in the repository root so GitHub displays it on the
project page. Keep both batch launchers and repository-wide Git and Codex
files there as well. Put supporting code, additional documentation, tests
and hooks under `data/`.

## Before each development task

1. Check `git status --short --branch -uall`, the index, current branch, upstream
   and both fetch and push URLs. Preserve user edits, staged work, untracked and
   ignored files. Do not switch branches or complete an in-progress Git operation
   on the user's behalf. The usual branch is `main` tracking `origin/main`.
2. Verify `origin` points only to `https://github.com/JramJAM/JAM-Network-Watchdog.git`
   or the equivalent GitHub SSH URL. Check `gh auth status` and use
   `gh api --hostname github.com repos/JramJAM/JAM-Network-Watchdog` to confirm the
   personal owner, repository ID `1493947919` and public visibility.
   Never change visibility, bypass checks or send work to a substitute repository.
3. Review `data/.githooks/pre-push`. On a new clone or after moving
   the project hooks, enable the current path with
   `git config --local core.hooksPath data/.githooks`. Preserve custom hooks.
   Recheck the path after a fast-forward and before pushing.
   Set `git config --local pull.ff only` and `git config --local push.default simple`.
   Use the owner's GitHub login and GitHub-provided noreply address for local
   commit identity. Never publish a personal email or a machine-derived identity.
4. From the project root, run
   `powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\data\Sync-Project.ps1`.
   This fetches, checks the branch and upstream, and fast-forwards a clean
   checkout with `--ff-only --no-overwrite-ignore` when it is only behind.
   With no arguments it never pushes. If ahead, keep local commits and review
   pending work before retrying a completed task. Stop for divergence,
   an unexpected branch or upstream, or work that would be overwritten.
   Never silently stash, discard, or commit unrelated work to make a pull succeed.
   Re-read these instructions if the fast-forward changes them.

## During development and at completion

- A clean existing commit is the baseline. Before editing, checkpoint eligible
  pre-existing project changes separately after review. Preserve unrelated and
  already staged work. Do not bundle unfinished changes into a task commit.
- Before staging and again before committing, inspect changed files, tracked
  files matching ignore rules (`git ls-files -ci --exclude-standard`), the full
  staged diff and metadata. Keep credentials, personal data, real host lists,
  settings, logs, generated code and machine-specific files out of history.
  Update ignore rules as needed. Review every outgoing commit, including older
  commits awaiting a retry. If history contains sensitive information, stop
  before pushing and explain the remediation without revealing the data.
- Keep real hosts, app names and legacy group IDs out of every tracked file,
  including examples, tests and documentation. Use loopback, dry run and an
  empty app list for new profiles. Keep all personal lists under
  `%LOCALAPPDATA%\NetworkWatchdog`. Review both Git hooks and their shared
  privacy check on each clone. Run `data/tests/Privacy.ps1` and
  `data/tests/Sync.ps1` when changing configuration, hooks or sync logic.
  Never print personal values in review output. Check for private values
  from other computers too, since the local profile cannot identify them.
- Validate each logical milestone. Run `data/tests/Smoke.ps1` as described
  in `data/tests/README.md` and add task-specific checks. Use isolated data and dry run.
  Do not install a Startup copy, disrupt monitoring, lock the workstation,
  terminate applications or schedule a real shutdown as part of testing.
  Delete temporary test files and directories immediately, even on failure or
  interruption. Verify cleanup, report any leftovers and preserve existing data
  and permanent project tests.
- Make focused local commits with descriptive messages for completed, tested
  work. Check `git diff --cached --check`. Preserve rollback points. Prefer a
  revert commit for a requested rollback.
- At task completion, fetch again. Record both full IDs with
  `$base, $tip = git rev-parse origin/main HEAD`. Check every outgoing snapshot with
  `powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\data\.githooks\check-privacy.ps1 -Range "$base..$tip"`.
  Review the metadata, messages and full diffs for that exact range privately.
  Do not assume that a clean final tree means earlier commits were clean.
- When the entire range is eligible, run
  `powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\data\Sync-Project.ps1 -ReviewedBase $base -ReviewedHead $tip`.
  Use the IDs just reviewed. If either changes, stop and review again.
  The helper rechecks the destination, privacy and Git state, pushes only
  the reviewed tip to `main`, then verifies local, upstream and GitHub IDs.
  Check status and report commit IDs, tests, sync results and remaining changes.
- On network or authentication failure, keep local commits, report the offline
  state and retry eligible work on the next task after review. Never claim
  synchronization without a fresh check. If a push is rejected, fetch and
  compare again. Only fast-forward when
  safe. Preserve both sides and ask before resolving a conflict or divergence.
  Never force-push, rewrite history, reset destructively or delete branches
  without the owner's explicit authorization.

## Windows system-adaptive theming

Windows Personalization is the single source of truth for appearance unless
the owner explicitly requests an exception. Preserve existing functionality.

- Follow Windows app light/dark mode, accent variations, transparency effects,
  scaling and accessibility settings. Respond to changes while running.
- Follow Windows 11 Fluent Design and use native theme resources, controls and
  system typography wherever practical. Apply them consistently to title bars,
  menus, dialogs, buttons, inputs, scrollbars and other surfaces.
- Where the framework lacks support, use Windows APIs and dynamic resources.
  Do not hardcode palettes, force modes or introduce independent appearance
  settings without explicit direction.
