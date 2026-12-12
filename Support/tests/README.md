# Check the JAM Watchdog program files

If **Watchdog Settings** won't open, you can check the files without starting
monitoring, adding a Startup copy, or changing your saved settings.

1. In File Explorer, open the folder containing both `.bat` files and `Support`.
2. Type `powershell` in the address bar and press **Enter**.
3. Run the following command only if you trust the files you downloaded.
   It runs the check in a separate Windows PowerShell process with the
   execution policy override limited to that process.

   ```powershell
   powershell.exe -NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -File .\Support\tests\Smoke.ps1
   ```

A result beginning with `PASS` means the check could read the launchers,
parse the scripts, validate temporary settings, and load Windows appearance
information. To check your network, use **Test hosts** in Watchdog Settings.

If the check fails, verify that the `Support` folder and both launchers came
from the same download. Extract a fresh copy into a new folder and try the
check again.

[Return to the JAM Watchdog instructions](../../README.md)
