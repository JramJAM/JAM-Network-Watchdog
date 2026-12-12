# Check the JAM Network Watchdog program files

If **JAM Network Watchdog Settings** won't open, you can check the files without starting
monitoring, adding a Startup copy, or changing your saved settings.

1. In File Explorer, open the folder containing `JAM Network Watchdog.bat`,
   `JAM Network Watchdog Settings.bat` and the `data` folder.
2. Type `powershell` in the address bar and press **Enter**.
3. Run the following command only if you trust the files you downloaded.
   It runs the check in a separate Windows PowerShell process with the
   execution policy override limited to that process.

   ```powershell
   powershell.exe -NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -File .\data\tests\Smoke.ps1
   ```

A result beginning with `PASS` means the check could read the launchers,
parse the scripts, validate temporary settings, match simulated processes,
verify dry-run actions, and load Windows appearance information. To check
your network, use **Test hosts** in Settings.

If the check fails, verify that the `data` folder and both launchers came
from the same download. Extract a fresh copy into a new folder and try the
check again.

## Check the app list in Settings

The optional interface test briefly opens and closes its own Settings
dialogs. Leave those windows alone until the check finishes. It uses
temporary dry-run settings, supplies example file names, and shows only
the test process in the picker. It never starts the monitor.

```powershell
powershell.exe -NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -File .\data\tests\AppEditor.ps1
```

Look for `PASS` to confirm adding, editing, unchecking, saving, removing
and restoring the empty app list.

## Check Git privacy protections

In a checkout with Git installed, run the following command to test the
privacy checks with synthetic hosts and apps in a temporary repository.

```powershell
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\data\tests\Privacy.ps1
```

The test checks the staged files and every outgoing commit, including a
private entry removed in a later commit. It also checks Git identities,
local settings, credential files and unreadable data.

## Check automatic GitHub sync

In a project checkout, run the following command to test the sync helper.

```powershell
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\data\tests\Sync.ps1
```

This test uses two temporary Git repositories on your PC. It checks that
sync can bring in new commits and send a reviewed change. It also checks
that sync stops for a changed destination, missing hooks, conflicting
history, local edits or a private file in an earlier commit. Both tests
run offline and leave your GitHub repository alone.

On each clone, review the hooks and set `git config --local core.hooksPath data/.githooks`
as described in [AGENTS.md](../../AGENTS.md). The hooks check the launcher
defaults, reject local runtime files and compare text with hosts and apps
saved on this PC. They cannot recognize every private value from another
computer. Review code, examples, tests and commit messages before sharing.

[Return to the JAM Network Watchdog instructions](../../README.md)
