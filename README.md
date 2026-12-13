# JAM Network Watchdog

**[Download the latest official release for Windows 11](https://github.com/JramJAM/JAM-Network-Watchdog/releases/latest)**

## Overview

JAM Network Watchdog records when devices on your network stop responding and when they come back. Use it to track a router that keeps dropping out or check whether a printer is reachable. After download, Settings and local checks work without an internet connection.

The app sends a short request called a **ping** from your PC. A device can answer even if a website it runs is down. After repeated misses, the app can lock your PC, close selected apps, or shut down Windows.

> [!WARNING]
> **Open `JAM Network Watchdog Settings.bat` first.** You can safely close Settings. If you start the **JAM Network Watchdog** monitor, minimize that window and leave it open. Closing it can trigger the selected actions immediately, even when every device is online. You could lose unsaved work.

[Requirements](#system-requirements) · [Installation](#installation) · [Getting Started](#getting-started) · [How to Use](#how-to-use) · [Stop monitoring](#stop-monitoring) · [Cancel a pending shutdown](#cancel-a-pending-shutdown) · [Troubleshooting](#troubleshooting)

## System Requirements

- A **Windows 11** PC with **Windows PowerShell 5.1** and **.NET Framework** with Windows Forms. Windows normally includes these components.
- Permission to run batch files and PowerShell scripts and save files in your Windows account.
- A device that answers pings from your PC. You don't need to install anything on the device.

## Installation

1. Open the [latest official release](https://github.com/JramJAM/JAM-Network-Watchdog/releases/latest) on GitHub.
2. Under **Assets**, choose the Windows ZIP named for JAM Network Watchdog. Skip the **Source code** links. The [December 12 release](https://github.com/JramJAM/JAM-Network-Watchdog/releases/tag/12122026) has a file named `JAM-Network-Watchdog-12122026.zip`.
3. In File Explorer, right-click the downloaded ZIP file, select **Extract All**, and choose a folder you can find again.
4. Open the extracted folder. Keep all the files together. There's no separate installer.

| What you see | Where to begin |
| --- | --- |
| A **JAM Network Watchdog** folder containing the monitor and **App** | Open **App** and double-click **JAM Network Watchdog Settings.bat**. This guide and its pictures are in **App**. |
| Two batch files beside a **data** folder | Open **JAM Network Watchdog Settings.bat** beside the monitor. The December 12 ZIP uses this layout. Its included guide describes that version. |

The pictures and safeguards below describe the updated application. The December 12 download predates the new confirmations, automatic repair backups and numbered event history.

Windows may hide the `.bat` ending. Look for **JAM Network Watchdog Settings** to begin.

### Upgrading an existing Startup copy

1. [Stop monitoring](#stop-monitoring) before switching copies. The previous Startup file may have either launcher name. Keep it somewhere safe outside Startup.
2. Extract the update into a **new folder**. Keep your old program folder and leave your local settings folder in place.
3. Open **JAM Network Watchdog Settings** from the new folder under the same Windows account. Check the host list, app check marks and timing. Select **Dry run** and **Save** before starting the updated monitor.
4. [Start a dry run](#start-continuous-monitoring). The monitor can now add its updated copy to Startup. A copy already in Startup is never replaced automatically.

### Where your hosts and apps are saved

All copies you run under the same Windows account on this PC read `%LOCALAPPDATA%\NetworkWatchdog\settings.json`. Even a newly extracted ZIP can show your saved hosts and apps. Settings tells you when it loads them from this account.

On a new account, the app starts in **Dry run** with only `127.0.0.1` (this PC), no required hosts and an empty app list. Keep the entire local `NetworkWatchdog` folder private. Its settings, event logs and older runtime files can contain device or app names.

Older settings can use a local `legacy-apps.json` file to identify groups of apps. If the app can't find that file for an older selection, it keeps the saved hosts, switches to dry run and asks you to choose the apps again. The updated editor asks before converting a group selection to individual names and keeps a private copy of the previous file.

## Getting Started

### Test a device once

1. Double-click **JAM Network Watchdog Settings.bat** and open the **Monitoring** tab.
2. Under **Monitored hosts**, enter `127.0.0.1` and select **Test hosts**. This address checks only your own PC. Look for `Reply from 127.0.0.1`.
3. Replace that address with your device's name or IP address. You can find it in the device's network settings. Enter one device (or *host*) per line and select **Test hosts** again. Look for a reply from each device.

![Monitoring tab showing a successful test of this PC and the default timing](docs/screenshots/monitoring.png)

Select **Cancel test** to stop a long list. For a one-time check, select **Close** and discard any unsaved edits when prompted. Testing doesn't save your list, start monitoring, or trigger actions.

### Start continuous monitoring

Start with **Dry run**. The monitor sends real pings and records the actions it would take. It won't lock your PC or close apps. It also won't schedule or cancel a shutdown.

**Even in dry run**, launching `JAM Network Watchdog.bat` tries to add it to Windows Startup so monitoring starts each time you sign in. If Startup already contains `watchdog.bat` from an earlier version, the launcher leaves it in place and skips adding a second copy.

If the monitor is already running or Settings warns about a different Startup copy, [stop monitoring](#stop-monitoring) first, then reopen Settings and test your devices again. Opening a second copy won't switch a running monitor to dry run.

1. On **Monitoring**, keep the devices that replied. Start with the default rule and **5** consecutive misses.
2. On **Failure response**, make sure **Dry run** is checked and select **Save**. An earlier setup may have left live actions enabled.
3. Double-click **JAM Network Watchdog.bat** once. The **JAM Network Watchdog** window starts minimized. Leave it running.
4. In Settings, select **Event history** → **Refresh**. Check that the newest `Monitoring started` entry shows the current time, `dry run` and the right host count.

## How to Use

### Choose when the monitor responds

On **Monitoring**, use **Consecutive misses per host** to set the limit for missed replies in a row. A reply resets that device's count to zero. The monitor checks each device once per round, then applies your **Failure rule**.

| Failure rule | When the response starts |
| --- | --- |
| **Any monitored host reaches the threshold** (default) | At least one device reaches the limit. |
| **All monitored hosts reach the threshold** | Every device is at the limit in the same round. |
| **Any required host reaches the threshold** | At least one device in **Required hosts** reaches the limit. Copy one or more entries from **Monitored hosts** into this box. |

To track a printer but act only on a router outage, monitor both devices. Choose **Any required host reaches the threshold** and enter just the router under **Required hosts**. Saving another rule clears this list.

A failure clears when all monitored devices reply in the same round. With the last rule, only the required devices need to reply in that round.

### Adjust the timing

| Setting | Default | What it controls |
| --- | --- | --- |
| **Startup grace period** | 5 seconds | The wait before the first check. |
| **Pause between hosts** | 5 seconds | The wait between devices. Use 0 to check them back to back. |
| **Normal check interval** | 60 seconds | The wait after a full round of checks. |
| **Countdown check interval** | 10 seconds | The wait between rounds during a real or simulated shutdown countdown. |
| **Shutdown delay** | 240 minutes (4 hours) | How long Windows waits to shut down. **0 means immediate shutdown in live mode.** |

The first three settings are on **Monitoring**. The last two are on **Failure response** and become available when you check **Schedule a forced shutdown**. A round can take longer if devices are slow to reply.

### Choose the actions

On **Failure response**, leave **Dry run** checked while you review the options. In live mode, the monitor carries out the actions you select. The lock and shutdown boxes start checked. The app list starts empty.

![Failure response in dry run with one checked sample app and one unchecked app](docs/screenshots/failure-response.png)

- **Lock the workstation** locks your PC as soon as the response starts. You'll need to unlock it yourself.
- **Force-close checked apps** closes matching apps immediately without asking you to save. Select **Uncheck all** to keep the list but skip this action.
- **Schedule a forced shutdown** starts the countdown. A forced shutdown can close every remaining app, including unchecked ones. If the devices recover in time, the monitor tries to cancel the shutdown. Check **Event history** for confirmation.

When you start live monitoring with shutdown enabled, the monitor also tries to cancel any pending Windows shutdown, even one scheduled by another program.

**To record outages only**, keep **Dry run** checked, clear the lock and shutdown boxes, select **Uncheck all**, then **Save**.

### Choose which apps to close

1. On **Failure response**, select **Add app...** to pick a running app or type its file name, such as `Example Player.exe`. Use **Browse...** to choose one or more `.exe` files.
2. New entries start checked. Use **Edit...** to change one name or **Remove** to take selected entries off the list.
3. Check only the apps you want to close on failure, then select **Save**.

The monitor matches file names, regardless of folder. It can close **every running copy** with a checked name. A dry run reports the selected actions even if the apps aren't running.

### Turn on live actions

1. After trying a dry run, save your work and [stop monitoring](#stop-monitoring).
2. Open **JAM Network Watchdog Settings.bat** → **Failure response**. Review every checked action, clear **Dry run**, and select **Save**. When the action summary appears, read it before selecting **Save settings**. Choose **Cancel** to go back.
3. Start **JAM Network Watchdog.bat**. Check the latest start entry in **Event history** for `live`.

### Read the results

Bring **JAM Network Watchdog** to the front to see replies and countdowns. A count of `2/5` means two misses in a row out of five. Minimize the window afterward.

In Settings, select **Event history** → **Refresh** to see up to 250 recent entries, newest at the bottom. Compare the times beside `No reply from` and `Reply restored from` to estimate how long a device missed pings.

New events identify hosts and apps by position in the saved lists when monitoring started. **Host #1** means the first host. **App #2** means the second app, counting unchecked entries too. The monitor window can show names. Older logs can still contain names, so keep them private.

The following example shows a simulated outage and recovery in dry run.

![Event history with missed pings, simulated actions and recovery](docs/screenshots/event-history.png)

### Save or change settings

**Save** stores changes for the next start. To restart monitoring, leave the monitor open, save your work, sign out of Windows, then sign back in. Check the latest start entry. If monitoring didn't start automatically, run **JAM Network Watchdog.bat** once.

- **Close** asks before discarding changes. Select **Cancel** to continue editing. Opening Settings again brings the existing window forward.
- **Restore defaults** resets both settings tabs to dry run, only `127.0.0.1` and no apps. This version ignores the old `default-targets.txt` file. Select **Close** to keep your saved lists or **Save** to replace them for all copies on this account.
- Settings follows Windows colors and text size. The **sun or moon button** switches Settings between light and dark. Select **Follow Windows** to return to the default. Appearance changes save immediately. Windows contrast themes take priority.
- Use **Tab** and **Shift + Tab** to move between controls. Use **Ctrl + Tab** to change tabs and **Space** to toggle a focused checkbox. On small displays, scroll to reach the remaining controls.

### Stop monitoring

There is no stop button. Leave **JAM Network Watchdog** open.

1. [Cancel any pending shutdown](#cancel-a-pending-shutdown) if needed and save your work.
2. Press **Windows + R**, type `shell:startup`, and press **Enter** to open [your Startup folder](https://support.microsoft.com/en-us/windows/experience/startup-boot/configure-startup-applications-in-windows).
3. Look for `JAM Network Watchdog.bat` or the older `watchdog.bat`. Move only the monitor's copies out of Startup into a separate folder. Leave unrelated files in place.
4. Sign out of Windows and sign back in. Check that no new monitor window opens. Running **JAM Network Watchdog.bat** again will try to restore automatic startup.

### Cancel a pending shutdown

While time remains, open a new **Command Prompt** from the Windows Start menu. Type `shutdown.exe /a`, press **Enter**, and check the Windows response. This [Windows command](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/shutdown) affects any pending shutdown on this PC. Saving settings won't cancel one.

The monitor's own countdown may continue. If the devices stay offline, check whether monitoring has stopped at the original deadline.

## Troubleshooting

| Problem | What to try |
| --- | --- |
| Settings won't open. | Extract the entire ZIP again. Keep the folder layout shown under [Installation](#installation). On a managed PC, ask whether scripts are allowed. |
| A device shows **No reply**. | Wake the device and test its current IP address. Some devices block pings even when they're working. |
| Settings rejects the list. | Remove duplicates, commas, and web addresses. Use one device name or IP address per line. Every required device must also be monitored. |
| Failures happen just after sign-in. | Increase **Startup grace period** to let your network connect, or allow more consecutive misses. |
| The **All** rule never triggers. | Remove `127.0.0.1` from the list. Your own PC can keep answering during a network outage. |
| The monitor reopened and took action. | Look for `Worker exited unexpectedly` in **Event history**. Closing the monitor can restart it with the latest saved settings and skip the usual wait for misses. |
| Changes seem to have no effect. | [Restart monitoring after saving](#save-or-change-settings). If Settings warns that Startup has a different copy, [stop monitoring](#stop-monitoring), then [start a dry run](#start-continuous-monitoring) from the updated folder. The launcher won't replace an existing Startup copy. |
| **Saved settings could not be read** appears. | Dry-run defaults are shown. Check the original file before saving. To repair it, re-enter your devices and apps, review the actions and select **Save**. Confirm the repair. The previous contents are kept as `settings.json.recovery-*.bak` in your local NetworkWatchdog folder. Reopen Settings to check your changes. |
| Settings changed elsewhere or won't save. | Keep the editor open and copy any changes you need. Check disk space and folder permissions. If the file changed, reopen Settings to review the latest version before applying your edits. |
| Monitoring stopped after an internal error. | Check free space, script permissions and that the full program folder is still available. Check Windows for any pending shutdown. Open Settings, verify **Dry run**, save and restart the monitor. |
| Event history is empty. | **Test hosts** doesn't create history. Check that **JAM Network Watchdog** is running, then select **Refresh**. |
| An app stayed open. | Check for `live` in the latest start entry. Compare the checked name with **Task Manager** → **Details** and look for errors in **Event history**. |
