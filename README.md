<img src="Disk%20Usage%20Icon.png" alt="Disk Usage" width="128">

# Disk Usage Report
![platform][platform-Jamf-shield] ![language][language-zshell-shield] ![ui][ui-swiftDialog-shield] ![language][language-html-shield]

**macOS** script for use in **Jamf** that finds the 50 largest items on the startup disk and in the user's home folder, then saves them in an HTML report on the user's Desktop.

---

## Overview

| Script | Scans Startup Disk | Scans Home Folder | HTML Report | Lists Local Snapshots | Deletes Anything |
|--------|--------------------|-------------------|-------------|-----------------------|------------------|
| Disk Usage Report | ✅ | ✅ | ✅ | ✅ | ❌ |

---

## Table of Contents

- [What It Does](#what-it-does)
- [Where It Looks](#where-it-looks)
- [How It Works](#how-it-works)
- [Usage](#usage)
- [Notes for Developers](#notes-for-developers)

---

## What It Does

- Shows a welcome dialog with the current free space so the user can continue or quit
- Finds the 50 largest files and folders on the Data volume (non-system files)
- Finds the 50 largest files and folders in the logged-in user's home folder
- Lists any local Time Machine snapshots
- Builds a branded HTML report on the user's Desktop and opens it in Safari
- Doesn't delete or change anything on the Mac computer

---

## Where It Looks

**Report:**
```
~/Desktop/Disk Usage Report <date>.html
```

**System-level paths:**
- `/System/Volumes/Data` (scanned with `du`)
- `/usr/local/bin/dialog`
- `/Library/Application Support/Dialog/Dialog.app`
- `/var/tmp/dialogDiskUsage.XXXXXX` (swiftDialog command file, removed on exit)
- `/var/tmp/diskUsage.XXXXXX/` (scan results, removed on exit)

**User paths (logged-in user only):**
- `~/` (scanned with `du`)
- `~/Desktop/`

**Commands:**
- `diskutil info -plist /` (volume name and free space)
- `tmutil listlocalsnapshots /` (local Time Machine snapshots)

**Log file:**
```
~/Library/Logs/ORG/Disk Usage Report <date>.log
```

---

## How It Works

1. **Pre-flight**
   - Makes sure a user is logged in and the script is running as root
   - Checks for swiftDialog 2.5.5 or later, and installs or updates it from GitHub if needed (verifies Team ID `PWA5E9TQ59` first)

2. **Welcome Dialog**
   - Shows the volume name and free space
   - **Continue** starts the scan; **Quit** or the info button exits without scanning

3. **Scan Disk Usage**
   - Opens a progress dialog with the **Done** button disabled
   - Runs `du` on the Data volume, then on the home folder, and keeps the 50 largest items from each
   - Moves the progress bar up slowly while each scan runs (up to 70% for the volume and 95% for the home folder)

4. **Build the Report**
   - Writes one HTML file with header cards for free space, home folder size, and local snapshot count
   - Free space card turns navy under 20% free and orange under 10%
   - Removes the `/System/Volumes/Data` prefix from paths so they read like normal paths

5. **Show Results**
   - Fills the progress bar, shows the report name, and enables **Done**
   - Opens the report in Safari as the logged-in user when **Done** is clicked

---

## Usage

Intended to be deployed as a Jamf policy:

- Must be run as root
- Software Center (Self Service) only
- Requires a logged-in user and swiftDialog (installed automatically if missing)

**Parameters:**

| Parameter | Variable | Description | Default |
|-----------|----------|-------------|---------|
| 4 | `debug_mode` | `true` skips the scan to test the dialogs, no report is made | `false` |
| 5 | `info_button_text` | Info button label (e.g. a KB number), leave blank to hide the button | *(blank)* |
| 6 | `info_button_url` | URL the info button opens, leave blank to hide the button | *(blank)* |

---

## Notes for Developers

- The swiftDialog command file is set to `644`, because `/usr/local/bin/dialog` runs Dialog.app as the logged-in user, and it can't read a root-only file. Without this, the progress bar never updates.
- The scan runs on `/System/Volumes/Data` instead of `/` because `du -x /` stays on the sealed system volume and skips everything firmlinked to the Data volume (`/Users`, `/Applications`, etc.)
- Progress is based on time, not real percent complete, since `du` doesn't report progress
- File and folder names are HTML-escaped (`&`, `<`, `>`) before going into the report
- The report's CSS is the same as the Computer Status Report's, including dark mode
- Temp files are removed by a `trap` on exit, so every exit path cleans up

[platform-Jamf-shield]: https://img.shields.io/badge/platform-Jamf-blue
[language-zshell-shield]: https://img.shields.io/badge/language-zshell-green
[ui-swiftDialog-shield]: https://img.shields.io/badge/ui-swiftDialog-yellow
[language-html-shield]: https://img.shields.io/badge/language-html-green