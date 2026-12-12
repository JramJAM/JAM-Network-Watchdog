# JAM Watchdog

JAM Watchdog checks whether network devices respond to pings from your Windows 11 PC. Use it to spot a router going offline, keep a history of intermittent connections, or have your PC respond automatically to a prolonged outage.

You choose which devices count, how many replies they can miss in a row, and what happens next. A ping checks whether a device answers over the network. A device can still reply when a website, file share, or other service on it has failed.

> [!WARNING]
> **Open `Watchdog Settings.bat` first.** Use **Test hosts** for a one-time check. Starting `watchdog.bat` also tries to add it to Windows Startup, even in **Dry run**.
>
> In live mode, Watchdog can lock this PC, force-close apps, and shut down Windows. **Closing the Network Watchdog window can trigger those actions immediately**, even when every device is online. You could lose unsaved work. [Stop monitoring safely](#stop-monitoring) or [cancel a pending shutdown](#cancel-a-pending-shutdown).

## Contents

- [Requirements and installation](#requirements-and-installation)
- [First run](#first-run) · [Test a device](#test-a-device-once) · [Start a dry run](#start-a-dry-run)
- [Settings reference](#settings-reference) · [Failure rules](#failure-rules) · [Timing](#timing-and-missed-replies) · [Actions](#failure-response) · [Appearance](#appearance)
- [Read the monitor and event history](#read-the-monitor-and-event-history)
- [Common workflows](#common-workflows) · [Enable live actions](#enable-live-actions)
- [Shutdown and recovery](#shutdown-and-recovery)
- [Stop or update Watchdog](#stop-or-update-watchdog)
- [Troubleshooting](#troubleshooting) · [Frequently asked questions](#frequently-asked-questions)
- [Data and privacy](#data-and-privacy) · [Uninstall](#uninstall) · [Get help](#get-help)

## Requirements and installation

Use a **Windows 11** desktop with **Windows PowerShell 5.1** (`powershell.exe`), **.NET Framework** with Windows Forms, and the standard Windows command-line tools. Your account needs permission to run batch files and PowerShell scripts and to write to your local application data and temporary folders. Automatic startup also needs write access to your Windows Startup folder.

For a network check, choose a device that accepts ping requests. You can test your own PC without a network connection. Closing apps is optional.

### Get the files

1. Sign in to GitHub with an account that has access to the [JAM Watchdog repository](https://github.com/JramJAM/JAM-Watchdog). The repository is private. There is no published installer or release package.
2. On the `main` branch, select **Code** → **Download ZIP**. See [GitHub's download instructions](https://docs.github.com/en/repositories/working-with-files/using-files/downloading-source-code-archives) if you need help finding the menu.
3. In File Explorer, right-click the ZIP, choose **Extract All**, and open the extracted folder. Keep the files together in a folder you can return to. No build or package installation is needed.
4. Find the two launchers and the `data` folder below. Only run scripts from a source you trust.

| File or folder | When to use it |
| --- | --- |
| `Watchdog Settings.bat` | Open the settings window to test hosts, choose rules and actions, or read recent events. You can close this window without affecting monitoring. |
| `watchdog.bat` | Start continuous monitoring with the saved settings. It also runs at sign-in once the Startup copy is in place. |
| `data` | Keep this folder beside both launchers. It contains the Settings interface, appearance support, and an optional file check. |

## First run

### Test a device once

1. Double-click **Watchdog Settings.bat**. You'll see three tabs. Select **Failure response** and make sure **Dry run** is checked. If Settings warns that Windows Startup has a different copy, [update Watchdog](#update-watchdog) before starting continuous monitoring.
2. On **Monitoring**, enter `127.0.0.1` under **Monitored hosts**. This address points back to your PC. Select **Test hosts**.
3. Wait for **Host test complete.** Look for `Reply from 127.0.0.1` and the round-trip time in milliseconds (ms) in the results box.
4. Replace `127.0.0.1` with a device name or IP address. You can usually find it in the device's network settings or your router's list of connected devices. Enter one device per line. Select **Test hosts** again and [resolve missing replies](#troubleshooting) before relying on a device.

**Test hosts** checks the list on screen once, even before you save. It doesn't save settings, start monitoring, add a Startup copy, or trigger actions. For a one-time test, select **Close** now.

### Start a dry run

A dry run sends real pings and records events. It simulates the selected actions without locking Windows, closing apps, scheduling a shutdown, or canceling one.

1. On **Monitoring**, keep the devices that passed the test, or use `127.0.0.1` to try monitoring on this PC alone. Choose **Any monitored host reaches the threshold** and set **Consecutive misses per host** to **5**.
2. On **Failure response**, confirm **Dry run** is checked. Select **Save** and look for the confirmation at the bottom.
3. Double-click **watchdog.bat** once to start monitoring now and at future sign-ins. If a monitor is already running, [restart monitoring](#save-or-discard-changes) instead. The running monitor keeps its previous mode until it restarts.
4. Open **Watchdog Settings** again if needed. Select **Event history** → **Refresh**. Check the time on the newest `Monitoring started` line. It should say `dry run`, show the rule and miss count, and list your devices.
5. After the startup delay, bring the **Network Watchdog** window to the front. Look for `All hosts replied.` and the wait until the next check. **Minimize this window and leave it open.** You can close **Watchdog Settings**.

## Settings reference

Open **Watchdog Settings.bat** to change these options. The defaults below apply to a new setup.

> [!IMPORTANT]
> Check **Dry run** before saving or starting the monitor. Saved settings can already be live. New profiles use dry run and loopback.

### Host lists

A **host** is a device identified by a name or an IP address. On **Monitoring**, type one entry per line. Spaces also work. Use a hostname with English letters, digits, dots, or hyphens, or enter an IPv4 or IPv6 address. Omit web prefixes, paths, port numbers, and commas.

| Field | Default | How to use it |
| --- | --- | --- |
| **Monitored hosts** | `127.0.0.1` | Enter at least one host. Watchdog checks every entry in order. Replace the default to check a device beyond your own PC. |
| **Required hosts** | Empty | Available only under **Any required host reaches the threshold**. Copy at least one entry from **Monitored hosts**. Saving a different rule clears the saved required list. |

Each entry can have up to 254 characters. Each list can have up to 2,048 characters when entries are separated by single spaces. Within a list, names that differ only in capitalization count as duplicates.

### Failure rules

Select a **Failure rule** on **Monitoring**. A **round** is one check of every monitored host. Each host has its own miss count. A reply resets that host's count to zero. Watchdog evaluates the rule after the round finishes.

| Failure rule | When the response starts | What clears the failure |
| --- | --- | --- |
| **Any monitored host reaches the threshold** (default) | One or more hosts reach the miss count. Use this when each device matters. | Every monitored host replies in one round. |
| **All monitored hosts reach the threshold** | All hosts are at the miss count together. Use this to detect a wider outage across several devices. | Every monitored host replies in one round. |
| **Any required host reaches the threshold** | At least one required host reaches the miss count. Other devices still appear in the results and logs. | Every required host replies in one round. Other hosts can still be offline. |

### Timing and missed replies

Enter whole numbers or use the arrow buttons. Only the shutdown delay is in **minutes**.

| Tab | Setting | Default | Allowed values and effect |
| --- | --- | ---: | --- |
| Monitoring | **Startup grace period (seconds)** | 5 | 0–99,999. Wait before the first normal check, for example while Wi-Fi connects. |
| Monitoring | **Pause between hosts (seconds)** | 5 | 0–99,999. Wait between consecutive hosts in a round. Use 0 to check them back to back. |
| Monitoring | **Normal check interval (seconds)** | 60 | 1–99,999. Wait after a round before starting the next one. |
| Monitoring | **Consecutive misses per host** | 5 | 1–2,147,483,647. With 1, a single missed reply puts that host at the threshold. |
| Failure response | **Countdown check interval (seconds)** | 10 | 1–99,999. Wait between rounds during a real or simulated shutdown countdown. |
| Failure response | **Shutdown delay (minutes)** | 240 | 0–5,256,000. The default is four hours. **0 requests immediate shutdown in live mode.** |

Each ping has a five-second timeout. Looking up hostnames, waiting for replies, and pausing between hosts all add time. For example, with three fast replies and the default pauses, a round takes about 10 seconds, followed by a 60-second wait. Allow for this extra time when choosing a threshold.

### Failure response

On **Failure response**, check each action you want to simulate or perform. **Dry run**, locking and shutdown start checked. The app list starts empty.

| Control | What it does |
| --- | --- |
| **Dry run** | Logs the selected actions, even for apps that aren't running. Clear it to allow live actions. |
| **Lock the workstation** | Requests a Windows lock as soon as the response starts. You must unlock the PC yourself. |
| **Force-close checked apps** | [Customize the list](#choose-which-apps-to-close) and check the executable names you want to close. Select **Uncheck all** to skip this action and keep the list. |
| **Schedule a forced shutdown** | Starts the shutdown countdown and enables both timing fields on this tab. Clear it to skip shutdown and use the normal check interval throughout an outage. |

The shutdown delay does **not** postpone locking or closing apps. Watchdog attempts those actions once when the response starts. In live mode it skips apps it cannot find and tries to close all matching processes it can access, without prompting you to save. A forced Windows shutdown can close **all** remaining apps, including those you left unchecked.

### Choose which apps to close

1. Open **Watchdog Settings.bat** → **Failure response**. Keep **Dry run** checked while you review your choices.
2. Select **Add app** to pick a running process or type its exact file name, such as `Example.exe`. You can find it in **Task Manager** → **Details**. Use the file name alone, including `.exe`. Spaces are fine. Paths, wildcards, and command arguments aren't supported.
3. You can also select **Browse** and choose one or more `.exe` files. Hold **Ctrl** to select several files. Watchdog saves only their names. New entries are checked. Adding an existing name again preserves its check mark.
4. Check or uncheck individual entries. Select one row and choose **Edit** to change its name. Select one or more rows and choose **Remove** to take them off the list. You can leave the list empty or add as many apps as you need.
5. Select **Save** and [apply your changes at the next start](#save-or-discard-changes). A dry-run failure logs each checked name in **Event history** even when that app isn't running.

Watchdog matches names regardless of capitalization. **Every accessible instance with that name can close, even in another folder.** Choose only apps you recognize. Avoid Windows components and the terminal hosting Watchdog. Closing that terminal can trigger another failure response.

The list starts empty. If Startup has an older launcher, [update Watchdog](#update-watchdog) before using the new list.

### Save or discard changes

- **Save** checks both tabs and writes the settings. The window stays open. If **Could not save settings** appears, select **OK**, correct the reported problem, and save again.
- **Restore defaults** fills in the two tabs. Review the hosts and **Dry run**, then select **Save** to keep the defaults. This leaves event history and appearance alone.
- **Close** or **Esc** closes Settings and discards unsaved edits to monitoring and actions.

**Saved changes take effect when the monitor next starts.** Launching another copy while it's running won't reload it.

1. If monitoring is active, save your work, leave **Network Watchdog** open, and sign out of Windows normally. Sign back in.
2. A matching Startup copy should start automatically at sign-in. If the monitor hasn't started, open Settings and check for a [different Startup copy](#update-watchdog) before double-clicking **watchdog.bat** yourself.
3. Select **Event history** → **Refresh** and verify the time and mode of the new `Monitoring started` entry.

> [!CAUTION]
> Leave **Network Watchdog** open. If it closes unexpectedly, a background process can restart it using the latest saved settings and start the failure response without waiting for the startup grace period or any missed replies. This can activate newly saved live actions.

### Appearance

Watchdog Settings follows Windows by default and responds to changes in Windows colors, accent, text size, and supported visual effects while open.

- Select the **sun or moon button** at the top right to switch just the Settings window to light or dark mode. Hover over it to see which mode it will select.
- Select **Follow Windows** to remove the override. This button appears when an override is active.
- A Windows contrast theme takes priority. While it is active, the switch is disabled and **Follow Windows** is hidden.

Appearance changes are saved immediately, even if you close Settings without selecting **Save**.

## Read the monitor and event history

For current results, bring **Network Watchdog** to the front. It shows replies, consecutive misses such as `2/5`, time remaining on Watchdog's own countdown, and the wait until the next check. Minimize the window when you're finished.

To investigate an outage later, open **Watchdog Settings** → **Event history**. Selecting the tab loads up to 250 recent lines, with the newest at the bottom. Select **Refresh** to see later events. Times include the local time zone offset.

| Look for | How to interpret it |
| --- | --- |
| `Monitoring started` | Check the timestamp, `dry run` or `live`, rule, threshold, and host list. An old entry alone doesn't confirm the monitor is still running. |
| `No reply from` | The first miss in a sequence. Watchdog keeps counting in the monitor window without logging every miss. |
| `Failure threshold reached by` | The rule was met. Read the next lines for simulated actions, live requests, or Windows errors. |
| `Worker exited unexpectedly` | The monitoring window closed or failed. The response can start without a network outage. |
| `Reply restored from` | This host replied again after one or more misses. If a response started, look for a separate recovery or shutdown cancellation message to confirm it cleared. |

## Common workflows

### Watch a router and a printer but act only on the router

1. On **Monitoring**, enter both addresses under **Monitored hosts**. Replace these example addresses with your own. The first represents the router.

   ```text
   192.0.2.1
   192.0.2.2
   ```

2. Select **Test hosts**. Choose **Any required host reaches the threshold** and enter only the router's address under **Required hosts**.
3. Set **Consecutive misses per host** to **3**. Keep **Dry run** checked, select **Save**, and [start or restart monitoring](#save-or-discard-changes).
4. If the printer stops replying, Watchdog logs the first miss. Three consecutive router misses trigger the simulation. A router reply clears it even if the printer is still offline.

### Record outages without taking action

1. Test the devices you want to track. Choose **Any monitored host reaches the threshold** to flag individual outages.
2. On **Failure response**, keep **Dry run** checked. Select **Uncheck all** for apps. Clear **Lock the workstation** and **Schedule a forced shutdown** to keep simulated actions out of the log.
3. Select **Save** and start monitoring with those settings. Use **Event history** to compare the first miss and the restored reply for each device.

### Enable live actions

1. Review a dry run first. Check that the chosen devices normally reply and that the timing tolerates brief interruptions. If monitoring is running, [stop it](#stop-monitoring) before saving live settings.
2. Open **Watchdog Settings.bat** → **Failure response**. Choose any combination of actions or use one of these examples.

   - **Lock only** — Check **Lock the workstation**. Select **Uncheck all** for apps and clear **Schedule a forced shutdown**.
   - **Shut down only** — Clear **Lock the workstation** and select **Uncheck all** for apps. Review [shutdown and recovery](#shutdown-and-recovery), check **Schedule a forced shutdown**, and set a delay long enough for a recovery check.

3. Save your open work and review every selected action. Clear **Dry run**, select **Save**, and double-click **watchdog.bat**. Check **Event history** for a new `Monitoring started` line that says `live`.
4. To return to simulation, check **Dry run**, select **Save**, and [apply the change at the next start](#save-or-discard-changes). Verify the new mode in the log.

## Shutdown and recovery

With **Schedule a forced shutdown** enabled in live mode, Watchdog tries to cancel a pending Windows shutdown at normal startup, before the first check. **This can affect a shutdown scheduled by another program.** If Windows reports an existing shutdown during an outage, Watchdog uses the countdown interval but cannot show how much time remains.

During a countdown, Watchdog checks for [recovery](#failure-rules) at the countdown interval. When the hosts recover, it tries to cancel the pending shutdown. Check **Event history** for confirmation. If scheduling fails, it retries while the outage continues. If cancellation fails, it retries on later checks that show recovery.

A short delay may expire before Watchdog detects recovery. In dry run, reaching the simulated deadline returns checks to the normal interval and monitoring continues. After any recovery, you must unlock Windows and reopen closed apps yourself.

### Cancel a pending shutdown

Watchdog has no cancel button. Saving new settings won't cancel an existing Windows shutdown. If you need to cancel it **while time remains** and have permission to do so, use the [Windows shutdown command](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/shutdown).

1. Open a new **Command Prompt** window from Start.
2. Enter the following command and press **Enter**.

   ```cmd
   shutdown.exe /a
   ```

3. Check the Windows response. The command applies to the PC's pending shutdown, whoever scheduled it. It cannot undo a shutdown already in progress.
4. Check **Network Watchdog** again. After manual cancellation, Watchdog can keep counting down and stop monitoring at its original deadline if the hosts haven't recovered. If it stops, review **Dry run** and your actions before [starting it again](#start-a-dry-run).

## Stop or update Watchdog

### Stop monitoring

There is no pause or stop button. Removing the Startup copy prevents the next automatic launch. End the current session normally to stop monitoring.

1. Resolve any pending shutdown and save your work. Leave **Network Watchdog** open.
2. Press **Windows + R**, enter `shell:startup`, and press **Enter**. This opens [your Windows Startup folder](https://support.microsoft.com/en-us/windows/experience/startup-boot/configure-startup-applications-in-windows).
3. Move JAM Watchdog's `watchdog.bat` out of Startup to a separate folder. Leave other programs' files alone. If there's no Watchdog copy, continue to the next step.
4. Sign out of Windows, then sign back in. Confirm that no new **Network Watchdog** window or start event appears. Running `watchdog.bat` again will try to restore automatic startup.

### Update Watchdog

1. [Stop monitoring](#stop-monitoring) and remove the old Startup copy as described above. The launcher never overwrites an existing `watchdog.bat` in Startup.
2. [Extract the new download](#get-the-files) into a new folder. Open **Watchdog Settings.bat** from that folder. Your account's saved settings remain available.
3. Check **Dry run**, test the hosts, review the actions, and select **Save**. Start the new **watchdog.bat** to create a fresh Startup copy.
4. Reopen Settings and check for Startup warnings. Verify the latest start event and mode before enabling live actions again.

## Troubleshooting

| Symptom | Likely cause and what to do |
| --- | --- |
| Settings won't open, or a window flashes and disappears. | Files may be missing, mixed between versions, or blocked. Extract the whole ZIP again. Check that `data` and both launchers are together. Run the [file check](#check-the-program-files) below. If your organization restricts scripts, ask your administrator for help. |
| **Check the host list** or **Could not save settings** appears. | Read the results box or dialog. Remove duplicates, URLs, and invalid entries. Check that every required host is also monitored. If the message mentions access, check write permission to the [local data folder](#data-and-privacy). |
| A device works but shows **No reply**. | The device may be asleep, the name may be wrong, or a firewall may block ping. Wake the device, confirm its current IP address, and test the IP directly. If only the name fails, check name resolution. Choose a different host if the device doesn't answer pings reliably. |
| Checks are slow or failures happen just after sign-in. | Hosts are checked one at a time. Reduce **Pause between hosts** or shorten the list. If the network takes time to connect, increase **Startup grace period** or **Consecutive misses per host**. |
| **Saved settings could not be read** appears. | An invalid or unreadable settings file causes a fallback to dry-run defaults. Back up `settings.json` if available. Re-enter your hosts and actions, confirm **Dry run**, save, and reopen Settings to verify. |
| Changes seem to be ignored. | Compare the latest start time and mode with when you saved. [Restart monitoring](#save-or-discard-changes). If Settings says Startup has a different copy, [update Watchdog](#update-watchdog). |
| Monitoring doesn't start at sign-in, or the Startup copy couldn't be checked. | A manual run can succeed even when the Startup copy fails. Check `shell:startup` for `watchdog.bat` and confirm access to the folder. A missing warning alone doesn't prove the copy exists. |
| No recent events appear. | **Test hosts** doesn't write monitoring history. Check the monitor window, select **Refresh**, and check access to the log folder. If the monitor failed to start, look for `watchdog-supervisor.log` there. |
| An app stayed open or shutdown failed. | Check the mode, selected actions, and errors in **Event history**. Compare the [checked app names](#choose-which-apps-to-close) with **Task Manager** → **Details**. Some apps run helpers under different names or restart themselves. Ask your administrator about permission errors. |
| The monitor reopened or actions began while hosts were online. | Look for `Worker exited unexpectedly`. Closing the monitor can trigger a response. Leave the window minimized and use the [stop procedure](#stop-monitoring). |

### Check the program files

1. Open the extracted folder containing both launchers in File Explorer. Type `powershell` in the address bar and press **Enter**.
2. For a trusted download, run this [included check](data/tests/README.md). The execution policy override applies only to the new PowerShell process.

   ```powershell
   powershell.exe -NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -File .\data\tests\Smoke.ps1
   ```

3. A result starting with `PASS` confirms the launcher and script checks, isolated settings validation, and Windows appearance check. It doesn't start monitoring or test your network. If it fails, verify the [requirements](#requirements-and-installation) and try a fresh extraction.

## Frequently asked questions

**Do I need to install anything on the devices I watch?**

No. They just need to be reachable and able to answer pings. All selected actions run on the Windows PC running Watchdog.

**Can I check a device without starting Watchdog at sign-in?**

Yes. Use **Monitoring** → **Test hosts** in Settings. Continuous monitoring always attempts to put a copy in Startup.

**Can I use a different app or receive an email alert?**

You can [add your own apps](#choose-which-apps-to-close) under **Failure response**. Watchdog reports events locally in the monitor and history. It has no email or push notification setting.

**Can I keep separate settings in two downloaded folders?**

Both copies use the same files for your Windows account. Only one monitor runs per Windows session. Keep one version in Startup and use the matching Settings launcher.

## Data and privacy

Watchdog sends ping requests to the addresses you enter, including in dry run. Hostnames can cause Windows to contact a name server. Local devices can be monitored without internet access. The application has no built-in log upload or telemetry service.

To find your files, paste `%LOCALAPPDATA%\NetworkWatchdog` into File Explorer's address bar and press **Enter**. Files appear as needed.

| File | Contents |
| --- | --- |
| `settings.json` | Saved host lists, rule, timing, mode, actions, and executable names with their check marks. Use Settings to edit these. |
| `appearance.txt` | The Settings window's appearance preference. |
| `watchdog-events.log` and `watchdog-events.log.1` | Timestamped events, hostnames or IP addresses, action results, and errors. When the current log reaches 1 MiB, the next write moves it to `.1`, replacing the previous archive. |
| `watchdog-supervisor.log` | Errors from the background process that starts and watches the monitor. |
| `watchdog-cmd-runtime.ps1` | A script generated by the monitor launcher. |

Watchdog also tries to copy `watchdog.bat` to the current user's Startup folder. During monitoring, a `NetworkWatchdog-…` folder in the Windows temporary directory holds the process ID (`worker.pid`) and current state (`state.xml`), including settings and miss counts. Watchdog normally removes this folder when the monitoring process ends.

Host lists and logs can identify your devices and network. Review them before sharing screenshots, logs, or backups.

## Uninstall

1. [Stop monitoring](#stop-monitoring) and make sure the Watchdog copy is out of Startup. Close **Watchdog Settings**.
2. Remove the extracted program folder and any old copies of `watchdog.bat` you set aside. Keep any personal files you placed in those folders.
3. **Optional cleanup** — Removing the program leaves your account's settings and history in place. To erase them, back up anything you need, then remove only `%LOCALAPPDATA%\NetworkWatchdog`. This also removes the appearance preference, any older default host list, and the generated script.

## Get help

If the problem persists, use [JAM Watchdog Issues](https://github.com/JramJAM/JAM-Watchdog/issues) with an account that has repository access. Include your Windows version, the steps that reproduce the problem, the mode shown in the latest start event, and the exact error. Remove private names, addresses, and personal paths first.
