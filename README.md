# JAM Network Watchdog

[**Download for Windows 11**](https://github.com/JramJAM/JAM-Network-Watchdog/releases/latest) · [First check](#getting-started) · [Stop monitoring](#stop-monitoring) · [Cancel a pending shutdown](#cancel-a-pending-shutdown) · [Troubleshooting](#troubleshooting)

## Overview

JAM Network Watchdog records when devices on your network stop responding and when they come back. You can track both a router and a printer, for example, and have Watchdog take action only if the router stops responding.

**Open JAM Network Watchdog Settings first.** On the **Monitoring** tab, **Test hosts** sends a short request called a *ping* to each device. You can try it once and close Settings without starting the monitor or changing Windows Startup.

![Monitoring tab showing a successful ping to this PC and the default limit of five consecutive misses](docs/screenshots/settings-monitoring.png)

> [!WARNING]
> **Keep the monitor window open and minimized.** Closing it can trigger the selected actions immediately, even if every device is online. In live mode, Watchdog can lock your PC, force-close apps and shut down Windows. You could lose unsaved work. Follow the [steps to stop monitoring](#stop-monitoring) when you're done.

## System Requirements

- Windows 11 with Windows PowerShell 5.1 and .NET Framework with Windows Forms. Windows normally includes both.
- Permission to run batch files and PowerShell scripts and save files in your Windows account.
- A device that answers pings from your PC. Local network checks work without internet access.

## Installation

1. Open the [latest release on GitHub](https://github.com/JramJAM/JAM-Network-Watchdog/releases/latest).
2. Under **Assets**, download the **JAM Network Watchdog** Windows ZIP. Skip the **Source code** links.
3. In File Explorer, right-click the ZIP, choose **Extract All** and open the extracted folder. Keep both batch files and the `data` folder together. There's no installer.
4. Double-click **JAM Network Watchdog Settings.bat**. Windows may hide the `.bat` ending.

**Used Watchdog before?** All copies under the same Windows account on this PC share settings. A fresh download can load live actions. If the monitor is running or Settings warns about a different Startup copy, [stop monitoring](#stop-monitoring) before switching copies. Keep the old folder until you've checked your settings in the new one.

## Getting Started

### Test a device once

1. On **Monitoring**, enter `127.0.0.1` under **Monitored hosts**. Select **Test hosts** and look for `Reply from 127.0.0.1`. This checks only your own PC.
2. Replace that address with the name or IP address of a device you want to check. You can find it in the device's network settings. Enter one device per line.
3. Select **Test hosts** again. A reply means the device answered the ping. A website or other service on that device could still be down.

For a one-time check, select **Close**. This discards unsaved edits. To keep checking, continue below.

### Start continuous monitoring

> [!IMPORTANT]
> When you start the monitor, it tries to add itself to **Windows Startup**, even in **Dry run**. That copy runs each time you sign in. Watchdog leaves an existing Startup copy in place.

1. On **Monitoring**, keep the devices you want to check. The default rule responds after any one device misses five pings in a row.
2. Open **Failure response**. Check **Dry run** and select **Save**. In this mode, Watchdog sends real pings and records what it would do. It won't lock your PC, close apps, schedule a shutdown or cancel one.
3. Double-click **JAM Network Watchdog.bat** once. The monitor starts minimized. Leave it running and use the [safe stopping steps](#stop-monitoring) when you're done.
4. In Settings, open **Event history** and select **Refresh**. Find the newest `Monitoring started` entry. Check the time, the words `dry run` and the list of devices.

If you only want to record outages, you can leave **Dry run** on indefinitely.

## How to Use

### Read the event history

Select **Event history** → **Refresh** to see up to 250 recent entries, newest at the bottom. Compare the times beside `No reply from` and `Reply restored from` to estimate how long a device was unreachable.

This example shows a simulated outage and recovery. The entries marked `Dry run` show which actions Watchdog would have taken.

![Event history showing a simulated loss of replies, a dry-run shutdown countdown and recovery](docs/screenshots/settings-event-history.png)

The monitor window shows individual replies and countdowns. A count of `2/5` means two missed replies in a row out of five. Minimize the window after checking it.

### Choose which devices can trigger a response

On **Monitoring**, set **Consecutive misses per host**. Watchdog counts misses separately for each device. A reply resets that device's count to zero. After checking every device once, Watchdog applies your **Failure rule**.

| Failure rule | When Watchdog responds |
| --- | --- |
| **Any monitored host reaches the threshold** | One or more devices reach the limit. This is the default. |
| **All monitored hosts reach the threshold** | Every device is at the limit in the same round. |
| **Any required host reaches the threshold** | A device in **Required hosts** reaches the limit. |

To monitor a printer but respond only to a router outage, enter your router and printer under **Monitored hosts**. Choose **Any required host reaches the threshold** and copy just the router's entry into **Required hosts**. Watchdog will record missed replies from the printer without starting a response for it. Saving a different rule clears the required list.

A failure clears when all monitored devices reply in the same round. With the required-host rule, only the required devices need to reply in that round.

### Choose the actions

Open **Failure response** and keep **Dry run** checked while you choose. On a new profile, the lock and shutdown options are checked and the app list is empty. The two apps shown here are examples.

![Failure response with Dry run enabled, one sample app checked and a four-hour shutdown delay](docs/screenshots/settings-failure-response.png)

| Option | What happens in live mode |
| --- | --- |
| **Lock the workstation** | Windows locks immediately. You'll need to unlock it yourself. |
| **Force-close checked apps** | Watchdog tries to close every running copy with a checked file name, regardless of folder. You won't be prompted to save. |
| **Schedule a forced shutdown** | Windows starts a countdown. Shutdown can close all remaining apps, including unchecked ones. If the devices recover in time, Watchdog tries to cancel the shutdown. Check **Event history** for confirmation. |

### Choose which apps to close

1. Select **Add app...** to pick a running app or type its file name, such as `Example Player.exe`. You can also use **Browse...** to select one or more `.exe` files.
2. New entries start checked. Use **Edit...** or **Remove** to change the list. **Uncheck all** keeps the names and skips force-closing them.
3. Check only the apps you want Watchdog to close, then select **Save**. A dry run can list a checked app even when it isn't running.

### Adjust the timing

| Tab | Setting | Default | What it controls |
| --- | --- | --- | --- |
| Monitoring | Startup grace period | 5 seconds | Time for the network to connect before the first check. |
| Monitoring | Pause between hosts | 5 seconds | Wait between devices. Use 0 to check them back to back. |
| Monitoring | Normal check interval | 60 seconds | Wait after a full round. Slow replies add to the total time. |
| Failure response | Countdown check interval | 10 seconds | Wait between rounds during a real or simulated shutdown countdown. |
| Failure response | Shutdown delay | 240 minutes (4 hours) | Time before shutdown. **0 means immediate shutdown in live mode.** |

The last two settings are available when **Schedule a forced shutdown** is checked.

### Save and apply changes

**Save** stores changes for the next monitor start. Starting a second copy won't update a running monitor. To restart it, save your work, leave the monitor open, sign out of Windows and sign back in. Check the latest start entry in **Event history**. If monitoring didn't start automatically, run **JAM Network Watchdog.bat** once.

- **Restore defaults** turns on **Dry run**, sets the host list to `127.0.0.1` and clears the required hosts and apps. Select **Close** to discard the reset or **Save** to replace your saved settings.
- The **sun or moon button** switches Settings between light and dark. Select **Follow Windows** to return to automatic changes. Appearance changes save immediately. Windows contrast themes take priority.
- Watchdog keeps settings and event history in `%LOCALAPPDATA%\NetworkWatchdog`. Keep this folder and any screenshots of your history private. They can contain device and app names.

### Enable live actions

With **Schedule a forced shutdown** enabled, starting live monitoring also tries to cancel any pending Windows shutdown, including one scheduled by another program.

1. Review your dry-run results, save your work and [stop monitoring](#stop-monitoring).
2. Open **JAM Network Watchdog Settings.bat** → **Failure response**. Review every checked action, app and delay. Clear **Dry run** only when you're ready, then select **Save**.
3. Start **JAM Network Watchdog.bat**. Check the latest `Monitoring started` entry for `live`.

### Stop monitoring

There is no stop button. **Leave the monitor window open** while you follow these steps.

1. [Cancel a pending shutdown](#cancel-a-pending-shutdown) if needed and save your work.
2. Press **Windows + R**, type `shell:startup` and press **Enter** to open [your Windows Startup folder](https://support.microsoft.com/en-us/windows/experience/startup-boot/configure-startup-applications-in-windows).
3. Move only Watchdog's launcher files out of Startup to a separate folder. Look for `JAM Network Watchdog.bat` and the older `watchdog.bat`. Leave unrelated files alone.
4. Sign out of Windows and sign back in. Check that the monitor stays closed. Running the monitor again will try to restore automatic startup.

### Cancel a pending shutdown

While the countdown is still running, open a new **Command Prompt**, type `shutdown.exe /a` and press **Enter**. Check the Windows response. This [Windows command](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/shutdown) affects any pending shutdown on the PC. Saving settings won't cancel one.

Watchdog's own countdown can continue after Windows cancels the shutdown. If the devices stay offline, check whether monitoring has stopped at the original deadline.

## Troubleshooting

| Problem | What to try |
| --- | --- |
| Settings won't open | Extract the whole ZIP again. Keep both launchers beside `data`. On a managed PC, check whether scripts are allowed. |
| A device shows **No reply** | Wake it and test its current IP address. Some devices block pings even when they're working. |
| Settings rejects the list | Use one name or IP address per line. Remove duplicates, commas and web addresses. Include each required device in **Monitored hosts**. |
| Failures happen just after sign-in | Increase **Startup grace period** or allow more consecutive misses. |
| The **All** rule never triggers | Remove `127.0.0.1` from the list. Your own PC can keep answering during a network outage. |
| Event history is empty | **Test hosts** doesn't create history. Check that the monitor is running and select **Refresh**. |
| A change has no effect | [Restart after saving](#save-and-apply-changes). If Settings warns about an older Startup copy, [stop monitoring](#stop-monitoring) and [start a dry run](#start-continuous-monitoring) from the new folder. |
| The monitor reopened and took action | Look for `Worker exited unexpectedly` in **Event history**. Closing the monitor can restart it with the latest saved settings and skip the wait for missed replies. |
| **Saved settings could not be read** | Watchdog shows dry-run defaults. Keep a private copy of `settings.json` before saving over it. Re-enter your devices and apps, review the actions, save and reopen Settings to verify them. |
| **Older app groups unavailable** | Watchdog switches to dry run. Choose the apps again, check your hosts and save the updated list. |
| An app stayed open | Check for `live` in the latest start entry. Compare the checked file name with **Task Manager** → **Details** and look for errors in **Event history**. |
