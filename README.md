# JAM Watchdog

JAM Watchdog checks network hosts from Windows. You choose how many consecutive
misses count as a failure and whether the rule applies to any host, all hosts
or a required subset. **Dry run** records the actions Watchdog would take.
Live responses can lock Windows, force-close selected apps and schedule a
forced shutdown.

The private source repository is [JramJAM/JAM-Watchdog](https://github.com/JramJAM/JAM-Watchdog).
Use the `main` branch on both computers.

## Set up another Windows computer

Use Windows 11 with Windows PowerShell 5.1 (`powershell.exe`), .NET Framework,
Windows Forms and the built-in Windows command-line tools. The settings editor
compiles its C# controls in memory with `Add-Type`. There is no separate build,
package restore, dependency manifest or lockfile.

For development, install Git for Windows, GitHub CLI and Codex. In PowerShell,
from the parent folder where you want to keep the project, run the following
once. Skip login if `gh auth status` already shows the authorized account.

```powershell
gh auth login --hostname github.com --git-protocol https --web
gh auth setup-git --hostname github.com
git clone https://github.com/JramJAM/JAM-Watchdog.git "JAM Watchdog"
Set-Location -LiteralPath ".\JAM Watchdog"
```

Open the cloned folder in Codex. Ask for the next development task as usual.
On its first task, Codex configures the local Git identity, fast-forward policy
and the [pre-push check](Support/.githooks/pre-push) according to [AGENTS.md](AGENTS.md).
Git keeps these settings local to each clone. The check uses GitHub CLI to
verify the destination, original repository ID and private visibility on every
push. It blocks the push if GitHub cannot confirm them.

## Configure and run

Keep the `Support` folder next to both batch launchers. The settings editor
loads its scripts and theme helper from there and reads the configuration
definitions from the top-level `watchdog.bat`.

1. Open **Watchdog Settings.bat**. Enter one hostname or IP address per line.
   Use **Test hosts** to check reachability. A device or firewall can block
   ping even if the device is online.
2. Review **Failure response** and leave **Dry run** selected while testing.
   Choose the response, save, and start Watchdog for the settings to take effect.
   A new profile uses `127.0.0.1` and dry run. Existing local settings take
   precedence. Check the box before running on an existing PC.
3. Run **watchdog.bat** when ready to enable monitoring. It installs a copy
   of itself in the current user's Startup folder if missing. It leaves any
   existing copy there untouched. Check **Event history** in the settings editor.

**Live mode can cause unsaved work to be lost.** Closing the worker unexpectedly
can trigger the configured failure response. With shutdown enabled, a live
start can also cancel a pending Windows shutdown. Use the smoke test below
for development without starting the monitor.

## What syncs

Before editing, Codex checks the working tree, fetches GitHub changes and
fast-forwards when safe. After validation it commits completed changes, pushes
the reviewed branch and verifies the remote commit. When switching PCs, wait
for the first task to report a successful push. Offline commits stay on their
original computer until Codex can retry them on a later task there. If the
branches diverge, Codex preserves both versions and reports the conflict.

This workflow runs during Codex development tasks. There is no background sync.
Opening the folder alone, editing files outside Codex or running Watchdog does
not transfer changes. Uncommitted edits and local Git credentials stay on the
computer where they were created.

Each Windows profile keeps its own data under `%LOCALAPPDATA%\NetworkWatchdog`.

| Local files | Purpose |
| --- | --- |
| `settings.json` | Host lists, rules, timing and actions |
| `appearance.txt` | Existing appearance preference |
| `watchdog-events.log`, `watchdog-events.log.1`, `watchdog-supervisor.log` | Event history and diagnostics |
| `watchdog-cmd-runtime.ps1` | Runtime extracted from the batch launcher |

Worker state under `%TEMP%\NetworkWatchdog-*` and the Windows Startup copy
also stay local. Configure each PC separately. A Git update does not replace a
running monitor or refresh an older Startup copy. The settings editor warns
when the Startup copy differs. Review that copy in `shell:startup` before
deciding whether to update it.

## Development check

Run this command from the repository root on a Windows desktop.

```powershell
powershell.exe -NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -File .\Support\tests\Smoke.ps1
```

The check parses the scripts and embedded supervisor, loads the Windows theme
helper, and exercises the settings reader with isolated data. It does not
start the monitor or change Startup or your saved settings.
