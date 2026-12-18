#!/bin/zsh --no-rcs

####################################################################################################
#
# Disk Usage Report
#
####################################################################################################
#
# Description
#
#   Uses swiftDialog to show progress while finding the 50 largest items on the Data volume
#   and in the user's home folder, saves an HTML report to their Desktop, then opens it in Safari.
#
####################################################################################################
#
# HISTORY
#
#   Version 1.0.0, 12.17.2026, Mike Fredette (@beatlemike)
#
####################################################################################################

####################################################################################################
#
# Global Variables
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Jamf Parameters
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

debug_mode="${4:-"false"}"              # Parameter 4 (eg: true = skip the scan to test the dialogs)
info_button_text="${5:-""}"             # Parameter 5 (eg: KB0012345, leave blank to hide)
info_button_url="${6:-""}"              # Parameter 6 (eg: KB article URL, leave blank to hide)

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# swiftDialog
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

dialog_binary="/usr/local/bin/dialog"
dialog_app="/Library/Application Support/Dialog/Dialog.app"
dialog_min_version="2.5.5"
dialog_team_id="PWA5E9TQ59"
dialog_command_file=$(/usr/bin/mktemp /var/tmp/dialogDiskUsage.XXXXXX)
/bin/chmod 644 "$dialog_command_file"

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Dialog Appearance
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

dialog_title="Your Organization Disk Usage Report"
[[ "$debug_mode" == "true" ]] && dialog_title="DEBUG MODE | $dialog_title"
banner_color="colour=#000080"
dialog_icon="SF=internaldrive"

# Only add the info button to the dialogs if it's set
info_button_options=()
[[ -n "$info_button_text" && -n "$info_button_url" ]] && info_button_options=(--infobuttontext "$info_button_text" --infobuttonaction "$info_button_url")

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Disk Info
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# The Data volume holds everything that isn't the sealed macOS system
data_volume="/System/Volumes/Data"
machine_name=$(/usr/sbin/scutil --get ComputerName)
disk_plist=$(/usr/sbin/diskutil info -plist /)
volume_name=$(/usr/bin/plutil -extract VolumeName raw -o - - <<< "$disk_plist")
free_bytes=$(/usr/bin/plutil -extract APFSContainerFree raw -o - - <<< "$disk_plist")
total_bytes=$(/usr/bin/plutil -extract APFSContainerSize raw -o - - <<< "$disk_plist")
free_gb=$(( free_bytes / 1000000000 ))
total_gb=$(( total_bytes / 1000000000 ))
free_percent=$(( free_bytes * 100 / total_bytes ))

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Scan Results
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

work_dir=$(/usr/bin/mktemp -d /var/tmp/diskUsage.XXXXXX)
volume_results="$work_dir/volume.txt"
home_results="$work_dir/home.txt"
current_progress=0

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# User
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Get the logged in user and their home folder
logged_in_user=$(/usr/bin/stat -f %Su /dev/console)
user_home=$(/usr/bin/dscl . -read "/Users/$logged_in_user" NFSHomeDirectory | /usr/bin/awk '{print $2}')

# Get the user's ID for runAsUser
logged_in_uid=$(/usr/bin/id -u "$logged_in_user" 2>/dev/null)

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Use the user's Logs folder if someone's logged in, otherwise the system Logs folder
if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
	log_dir="/Library/Logs/ORG"
else
	log_dir="$user_home/Library/Logs/ORG"
fi
log_name="Disk Usage Report $(/bin/date "+%Y-%m-%d %H.%M.%S").log"
logfile="$log_dir/$log_name"

####################################################################################################
#
# Functions
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Logs a timestamped message to terminal
logMe() {
	local msg="$1"
	local notimestamp="$2"

	if [[ -z "$msg" || -n "$notimestamp" ]]; then
		echo "$msg"
		[[ -n "$logfile" ]] && echo "$msg" >> "$logfile"
		return
	fi

	local ts
	ts=$(date "+%b %e %T")

	echo "$ts $msg"
	[[ -n "$logfile" ]] && echo "$ts $msg" >> "$logfile"
}

# Logs a success message
logSuccess() {
	logMe "✅ $1"
}

# Logs a warning message
logWarn() {
	logMe "⚠️ $1"
}

# Logs an error message
logError() {
	logMe "❌ $1"
}

# Logs the closing banner and exits with the given code
exitScript() {
	logMe ""
	logMe "================================================================" "banner"
	if [[ "$1" -eq 0 ]]; then
		logMe " ✅ Disk Usage Report Complete" "banner"
	else
		logMe " ❌ Disk Usage Report Failed ($1)" "banner"
	fi
	logMe "================================================================" "banner"

	exit "$1"
}

# Removes the swiftDialog command file and scan results (runs automatically on exit)
cleanUp() {
	/bin/rm -f "$dialog_command_file"
	/bin/rm -rf "$work_dir"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# swiftDialog Install & Check
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Downloads the latest swiftDialog pkg from GitHub and installs it if the Team ID checks out
installDialog() {
	local dialog_url temp_dir team_id

	dialog_url=$(/usr/bin/curl -sL --fail "https://api.github.com/repos/swiftDialog/swiftDialog/releases/latest" | /usr/bin/awk -F '"' '/browser_download_url/ && /pkg"/ { print $4; exit }')
	if [[ -z "$dialog_url" ]]; then
		logError "Couldn't find the swiftDialog download URL"
		return 1
	fi

	temp_dir=$(/usr/bin/mktemp -d /private/tmp/dialogInstall.XXXXXX)
	/usr/bin/curl -sL --fail "$dialog_url" -o "$temp_dir/Dialog.pkg"
	team_id=$(/usr/sbin/spctl -a -vv -t install "$temp_dir/Dialog.pkg" 2>&1 | /usr/bin/awk '/origin=/ {print $NF}' | /usr/bin/tr -d '()')

	if [[ "$team_id" != "$dialog_team_id" ]]; then
		logError "swiftDialog Team ID check failed (got: ${team_id:-nothing})"
		/bin/rm -rf "$temp_dir"
		return 1
	fi

	/usr/sbin/installer -pkg "$temp_dir/Dialog.pkg" -target / > /dev/null
	/bin/rm -rf "$temp_dir"
	logSuccess "swiftDialog $("$dialog_binary" --version) installed"
}

# Makes sure swiftDialog is installed and new enough, installs or updates it if not
checkDialog() {
	local dialog_version
	autoload -Uz is-at-least

	if [[ ! -e "$dialog_app" ]]; then
		logWarn "swiftDialog not found, installing"
		installDialog
		return
	fi

	dialog_version=$("$dialog_binary" --version)
	if is-at-least "$dialog_min_version" "$dialog_version"; then
		logSuccess "swiftDialog $dialog_version found"
	else
		logWarn "swiftDialog $dialog_version is older than $dialog_min_version, updating"
		installDialog
	fi
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# swiftDialog Dialogs
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Shows the welcome dialog and returns the button the user clicked as the exit code
showWelcomeDialog() {
	"$dialog_binary" \
		--icon "$dialog_icon" \
		--message "This will find the 50 largest items on **${volume_name}** and in your home folder, then save a report to your Desktop.  \n\n**Free Space:** ${free_gb} GB of ${total_gb} GB (${free_percent}%)  \n\nThis can take a few minutes. Click **Continue** to start." \
		--bannerimage "$banner_color" \
		--bannertitle "$dialog_title" \
		--button1text "Continue" \
		--button2text "Quit" \
		"${info_button_options[@]}" \
		--messageposition top \
		--height 400 \
		--width 720 \
		--moveable \
		--ontop
}

# Opens the progress dialog in the background so the script can keep updating it
showProgressDialog() {
	"$dialog_binary" \
		--icon "$dialog_icon" \
		--message "Finding what's using the most space on **${volume_name}** …" \
		--bannerimage "$banner_color" \
		--bannertitle "$dialog_title" \
		--commandfile "$dialog_command_file" \
		--button1text "Done" \
		--button1disabled \
		"${info_button_options[@]}" \
		--progress 100 \
		--progresstext "Getting ready …" \
		--messageposition top \
		--height 400 \
		--width 720 \
		--moveable &
	dialog_pid=$!
	/bin/sleep 1
}

# Sends a command (eg: "progress: 50") to the open progress dialog
updateDialog() {
	echo "$1" >> "$dialog_command_file"
	/bin/sleep 0.3
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Disk Usage Scan
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Saves the 50 largest items in a folder, creeping the progress bar up to a stopping point
scanDiskUsage() {
	local scan_path="$1"
	local results_file="$2"
	local progress_stop="$3"
	local scan_pid

	updateDialog "progresstext: Analyzing ${scan_path} …"
	SECONDS=0
	/usr/bin/du -axh "$scan_path" 2>/dev/null | /usr/bin/sort -hr | /usr/bin/head -n 50 > "$results_file" &
	scan_pid=$!

	while /bin/kill -0 "$scan_pid" 2>/dev/null; do
		(( current_progress < progress_stop )) && (( current_progress++ ))
		updateDialog "progress: $current_progress"
		/bin/sleep 2
	done

	current_progress=$progress_stop
	updateDialog "progress: $current_progress"
	logSuccess "Scanned $scan_path in $(( SECONDS / 60 ))m $(( SECONDS % 60 ))s"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# HTML Report
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Escapes &, < and > so file names can't break the HTML
htmlEscape() {
	local text="$1"
	text="${text//&/&amp;}"
	text="${text//</&lt;}"
	text="${text//>/&gt;}"
	echo -E "$text"
}

# Adds a status card to the report header (class is ok, warn or bad)
statCard() {
	local card_class="$1"
	local label="$2"
	local value="$3"
	local detail="$4"
	local icon="&#10003;"

	[[ "$card_class" == "warn" ]] && icon="!"
	[[ "$card_class" == "bad" ]] && icon="&#10007;"
	stat_cards+="<div class=\"stat $card_class\"><div class=\"lbl\">$label</div><div class=\"val\"><span class=\"icon\">$icon</span>$value</div><div class=\"detail\">$(htmlEscape "$detail")</div></div>"$'\n'
}

# Turns a scan results file into table rows (removes the Data volume prefix from paths)
getItemRows() {
	local results_file="$1"
	local size item_path

	while IFS=$'\t' read -r size item_path; do
		[[ "$item_path" == "$data_volume"/* ]] && item_path="${item_path#$data_volume}"
		echo -E "<tr><td class=\"size\">$size</td><td class=\"path\">$(htmlEscape "$item_path")</td></tr>"
	done < "$results_file"
}

# Writes the full HTML report to report_path
writeReport() {
	local generated free_class home_size snapshot_list snapshot_count snapshot_rows snapshot
	generated=$(/bin/date '+%A, %B %-d, %Y %-I:%M %p')
	home_size=$(/usr/bin/head -n 1 "$home_results" | /usr/bin/cut -f1)

	# Free space card turns navy under 20% and orange under 10%
	free_class="ok"
	(( free_percent < 20 )) && free_class="warn"
	(( free_percent < 10 )) && free_class="bad"

	# Local Time Machine snapshots
	snapshot_list=$(/usr/bin/tmutil listlocalsnapshots / 2>/dev/null | /usr/bin/grep -v "^Snapshots for")
	snapshot_count=$(/usr/bin/grep -c . <<< "$snapshot_list")
	snapshot_rows=""
	for snapshot in ${(f)snapshot_list}; do
		snapshot_rows+="<tr><td class=\"path\">$(htmlEscape "$snapshot")</td></tr>"$'\n'
	done
	[[ -z "$snapshot_rows" ]] && snapshot_rows="<tr><td>None found</td></tr>"

	stat_cards=""
	statCard "$free_class" "Free Space" "${free_gb} GB (${free_percent}%)" "$volume_name, ${total_gb} GB total"
	statCard "ok" "Home Folder" "$home_size" "$user_home"
	statCard "$([[ "$snapshot_count" -gt 0 ]] && echo warn || echo ok)" "Local Snapshots" "$snapshot_count" "Time Machine snapshots on this Mac"

	/bin/cat > "$report_path" <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Disk Usage Report</title>
<style>
	/* Your Organization brand palette */
	:root {
		--org-primary: #000080;  --org-accent: #000080;  --avocado: #A4D65E;  --citrus: #FF7500;
		--white: #FFFFFF;  --bay-brown: #CFBAB0;  --black: #121212;  --eggshell: #F2EEE8;

		--bg: var(--eggshell);  --card: var(--white);  --text: var(--black);  --muted: #4a4a4a;
		--heading: var(--org-primary);  --border: #e2dcd3;  --row-alt: #f8f6f2;  --hover: #ebe5dc;
	}
	@media (prefers-color-scheme: dark) {
		:root {
			--bg: var(--black);  --card: #1c1c1c;  --text: var(--eggshell);  --muted: var(--bay-brown);
			--heading: var(--white);  --border: #2e2e2e;  --row-alt: #232323;  --hover: #000062;
		}
	}
	* { box-sizing: border-box; }
	body {
		margin: 0;
		font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Helvetica Neue", sans-serif;
		font-size: 14px; line-height: 1.5;
		background: var(--bg); color: var(--text);
	}
	.hero { background: var(--org-primary); border-bottom: 5px solid var(--white); color: var(--white); padding: 32px 40px; }
	.hero h1 { margin: 0 0 4px; font-size: 28px; font-weight: 600; letter-spacing: -0.01em; }
	.hero .meta { color: var(--eggshell); font-size: 13px; }
	.stats { display: flex; flex-wrap: wrap; gap: 14px; margin-top: 22px; }
	.stat {
		flex: 1 1 260px; max-width: 380px;
		display: flex; flex-direction: column; gap: 6px;
		background: rgba(255,255,255,.08); border: 1px solid rgba(255,255,255,.2);
		border-left-width: 5px; border-radius: 10px; padding: 12px 18px;
	}
	.stat.ok   { border-left-color: var(--avocado); }
	.stat.warn { border-left-color: var(--org-accent); }
	.stat.bad  { border-left-color: var(--citrus); }
	.stat .lbl { font-size: 11px; text-transform: uppercase; letter-spacing: .06em; color: var(--eggshell); }
	.stat .val { display: flex; align-items: center; gap: 10px; font-size: 18px; font-weight: 600; color: var(--white); }
	.stat .icon {
		flex: none; width: 24px; height: 24px; border-radius: 50%;
		display: inline-flex; align-items: center; justify-content: center;
		font-size: 13px; font-weight: 700; color: var(--black);
	}
	.stat.ok   .icon { background: var(--avocado); }
	.stat.warn .icon { background: var(--org-accent); }
	.stat.bad  .icon { background: var(--citrus); }
	.stat .detail { font-family: "SF Mono", Menlo, monospace; font-size: 12px; color: var(--bay-brown); word-break: break-all; }
	main {
		display: grid; gap: 24px; padding: 32px 40px; max-width: 1800px;
		grid-template-columns: repeat(auto-fit, minmax(480px, 1fr));
		align-items: start;
	}
	.card {
		background: var(--card); border: 1px solid var(--border); border-radius: 12px;
		box-shadow: 0 1px 3px rgba(0,0,0,.06), 0 4px 12px rgba(0,0,0,.03); overflow: hidden;
	}
	.card.wide { grid-column: 1 / -1; }
	.card h2 {
		margin: 0; padding: 16px 20px; font-size: 16px; font-weight: 600; color: var(--heading);
		display: flex; justify-content: space-between; align-items: baseline; gap: 12px;
		border-bottom: 1px solid var(--border); border-left: 4px solid var(--org-accent);
	}
	.card h2 .count { font-size: 12px; font-weight: 500; color: var(--muted); white-space: nowrap; }
	.card .note { margin: 0; padding: 12px 20px; color: var(--muted); font-size: 12px; border-top: 1px solid var(--border); }
	table { width: 100%; border-collapse: collapse; }
	th {
		text-align: left; padding: 10px 20px; font-size: 11px; font-weight: 600; text-transform: uppercase;
		letter-spacing: .06em; color: var(--muted); background: var(--row-alt); border-bottom: 1px solid var(--border);
	}
	td { padding: 9px 20px; border-bottom: 1px solid var(--border); vertical-align: top; word-break: break-word; }
	tr:last-child td { border-bottom: none; }
	tr:hover td { background: var(--hover); }
	td.size { width: 90px; white-space: nowrap; font-weight: 600; color: var(--heading); }
	td.path { font-family: "SF Mono", Menlo, monospace; font-size: 12px; word-break: break-all; }
	footer { padding: 0 40px 32px; color: var(--muted); font-size: 12px; }
	@media (max-width: 600px) {
		.hero, main, footer { padding-left: 16px; padding-right: 16px; }
		main { grid-template-columns: 1fr; }
	}
</style>
</head>
<body>
<header class="hero">
	<h1>Disk Usage Report</h1>
	<div class="meta">$(htmlEscape "$machine_name") &middot; Generated $generated</div>
	<div class="stats">
$stat_cards
	</div>
</header>
<main>
	<section class="card">
		<h2>Largest Items on $(htmlEscape "$volume_name") <span class="count">Top 50, non-system files</span></h2>
		<table>
<tr><th>Size</th><th>Folder or File</th></tr>
$(getItemRows "$volume_results")
		</table>
	</section>
	<section class="card">
		<h2>Largest Items in Home Folder <span class="count">Top 50</span></h2>
		<table>
<tr><th>Size</th><th>Folder or File</th></tr>
$(getItemRows "$home_results")
		</table>
	</section>
	<section class="card wide">
		<h2>Local Time Machine Snapshots <span class="count">$snapshot_count found</span></h2>
		<table>
$snapshot_rows
		</table>
		<p class="note">Local snapshots use disk space, macOS removes them automatically when space runs low.</p>
	</section>
</main>
<footer>Report saved to $(htmlEscape "$report_path")</footer>
</body>
</html>
EOF

	/usr/sbin/chown "$logged_in_user" "$report_path"
	logSuccess "Report written to $user_home/Desktop"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Run As User
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Runs a command as the logged in user (eg: opening files in their session)
runAsUser() {
	/bin/launchctl asuser "$logged_in_uid" /usr/bin/sudo -u "$logged_in_user" "$@"
}

####################################################################################################
#
# Do The Thing
#
####################################################################################################

/bin/mkdir -p "$log_dir"
[[ "$log_dir" == "$user_home"* ]] && /usr/sbin/chown -R "$logged_in_user" "$log_dir"
trap cleanUp EXIT
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Begin Log
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "================================================================" "banner"
logMe " Disk Usage Report" "banner"
logMe "================================================================" "banner"
logMe ""

# Make sure someone is actually logged in
if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
	logError "No user logged in"
	exitScript 1
fi

logSuccess "Logged in user: $logged_in_user"
logSuccess "User home: $user_home"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Pre-flight
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Pre-flight" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

if [[ $(/usr/bin/id -u) -ne 0 ]]; then
	logError "This script must be run as root"
	exitScript 1
fi

if ! checkDialog; then
	logError "swiftDialog isn't available"
	exitScript 1
fi

logSuccess "Volume: $volume_name on $machine_name"
logSuccess "Free Space: ${free_gb} GB of ${total_gb} GB (${free_percent}%)"
[[ "$debug_mode" == "true" ]] && logWarn "Debug mode is on, the disk scan will be skipped"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Welcome Dialog
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Welcome Dialog" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

showWelcomeDialog
welcome_result=$?

case $welcome_result in
	0)
		logSuccess "$logged_in_user clicked Continue"
		;;
	2)
		logMe "$logged_in_user clicked Quit"
		exitScript 0
		;;
	3)
		logMe "$logged_in_user clicked $info_button_text"
		exitScript 0
		;;
	*)
		logWarn "Welcome dialog closed with exit code $welcome_result"
		exitScript 1
		;;
esac
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Scan Disk Usage
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Scan Disk Usage" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

report_name="Disk Usage Report $(/bin/date +%Y-%m-%d\ %H.%M.%S).html"
report_path="$user_home/Desktop/$report_name"

showProgressDialog

if [[ "$debug_mode" == "true" ]]; then
	updateDialog "progresstext: DEBUG MODE, skipping the scan …"
	for current_progress in 20 40 60 80 95; do
		updateDialog "progress: $current_progress"
		/bin/sleep 1
	done
else
	scanDiskUsage "$data_volume" "$volume_results" 70
	scanDiskUsage "$user_home" "$home_results" 95

	updateDialog "progresstext: Building your report …"
	writeReport

	if [[ ! -f "$report_path" ]]; then
		logError "Couldn't find the report on the Desktop"
		updateDialog "quit:"
		exitScript 1
	fi
fi
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Show Results
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Show Results" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

updateDialog "progress: 100"
updateDialog "progresstext: Analysis complete"
updateDialog "message: Your report has been saved to your Desktop as **${report_name}**  \n\nIt will open in Safari when you click **Done**."
updateDialog "button1: enable"

# Wait for the user to click Done
wait "$dialog_pid"
logSuccess "$logged_in_user clicked Done"

if [[ "$debug_mode" == "true" ]]; then
	logSuccess "Debug run finished"
	exitScript 0
fi

runAsUser /usr/bin/open -a Safari "$report_path"
logSuccess "Opened the report in Safari"

####################################################################################################
#
# Exit
#
####################################################################################################

exitScript 0