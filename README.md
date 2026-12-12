# JAM Watchdog

JAM Watchdog checks whether devices on your network respond to pings from
your Windows 11 PC. You choose how many missed replies count as a failure
and what happens next.

> [!WARNING]
> **Open `Watchdog Settings.bat` before running `watchdog.bat`.** Check that
> **Dry run** is on. In live mode, Watchdog can lock your PC, force-close
> apps, and shut down Windows. You could lose unsaved work.

## Set up a dry run

Extract the entire download. Keep both `.bat` files and the `Support` folder
together. Watchdog uses Windows PowerShell 5.1 and .NET Framework.

1. Double-click **Watchdog Settings.bat**. On **Failure response**, check
   **Dry run** to log the selected actions without carrying them out.
2. On **Monitoring**, enter one hostname or IP address per line under
   **Monitored hosts**. Replace `127.0.0.1` with the address of a device
   you want to check. The default address only tests your own PC.
3. Select **Test hosts**. This checks each address once without starting
   monitoring. If a device doesn't reply, check the address and whether
   the device or its firewall blocks ping.
4. Choose a [failure rule](#choose-a-failure-rule) and set **Consecutive
   misses per host**. Leave **Dry run** checked and select **Save**.

Dry run is the default on a new PC. Saved settings can enable live mode. If you select
**Restore defaults**, check **Dry run** again before saving.

## Start monitoring

**Even in dry run**, starting Watchdog adds `watchdog.bat` to your Windows
Startup folder so it runs when you sign in. If Settings warns that Startup
has a different copy, [update that copy first](#stop-monitoring-or-update-watchdog).

1. Double-click **watchdog.bat**. Leave the **Network Watchdog** window
   minimized. **Closing it can trigger the failure response immediately**,
   even if every host is online.
2. In **Watchdog Settings**, open **Event history** and select **Refresh**.
   Find the latest `Monitoring started` entry. Check that it says `dry run`
   and lists the devices you chose.
3. Close **Watchdog Settings** when you're done. Monitoring continues.

## Choose a failure rule

Each host has its own count of consecutive misses. A reply resets that
host's count. The default threshold is **5 misses**.

| Failure rule | What clears the failure |
| --- | --- |
| Any monitored host reaches the threshold | All monitored hosts reply in the same check. |
| All monitored hosts reach the threshold | All monitored hosts reply in the same check. |
| Any required host reaches the threshold | All required hosts reply in the same check. |

To watch a router and a printer but act only if the router stops replying,
list both under **Monitored hosts**. Choose **Any required host reaches the
threshold** and enter just the router's address under **Required hosts**.

By default, Watchdog waits 5 seconds before the first check, pauses 5 seconds
between hosts, and waits 60 seconds after each round.

## Turn on live actions

On **Failure response**, clear any actions you don't want. A new configuration
starts with locking and shutdown selected and an empty app list.

- **Lock the workstation** locks Windows as soon as Watchdog detects a failure.
- **Force-close selected apps** closes apps immediately without asking you
  to save. No apps are included in this version.
- **Schedule a forced shutdown** starts a countdown. The default delay is
  240 minutes (4 hours). **A delay of 0 means immediate shutdown.** During
  the countdown, the default pause between checks is 10 seconds.

When the hosts recover, Watchdog tries to cancel the pending shutdown.
You'll need to unlock Windows and reopen any closed apps yourself. Starting
Watchdog in live mode with shutdown enabled can also cancel a Windows
shutdown scheduled by another program.

When you're ready, clear **Dry run** and select **Save**. **Saved changes
take effect the next time monitoring starts.** Save your work, sign out of
Windows, and sign back in. Check **Event history** for a new
`Monitoring started` entry that says `live`.

## Stop monitoring or update Watchdog

1. Save your work. Leave the **Network Watchdog** window open.
2. Press **Windows + R**, enter `shell:startup`, and press **Enter**.
3. Move `watchdog.bat` out of the Startup folder to prevent
   automatic starts. Sign out of Windows normally to end the session.
4. Sign back in. Watchdog will stay off until you run **watchdog.bat** again.

**To update**, follow the steps above first. Watchdog won't replace an
existing Startup copy. Extract the new version, open **Watchdog Settings.bat**
from the new folder, check **Dry run**, and select **Save**. Run the new
**watchdog.bat** to start monitoring and create a fresh Startup copy.

## Troubleshooting

- **Settings won't open.** Check that you extracted the entire folder.
  You can [check the program files](Support/tests/README.md) without
  starting the monitor.
- **Saved changes haven't taken effect.** Starting a second copy won't
  reload the running monitor. If Settings warns that Startup has a different
  copy, follow the update steps above. Otherwise, sign out and back in.
- **You need to review an incident.** Select **Event history** > **Refresh**
  to see up to 250 recent events. Watchdog stores your settings and logs
  in `%LOCALAPPDATA%\NetworkWatchdog`. Remove hostnames and IP addresses
  before sharing logs or screenshots.
