#!/bin/bash
#
# httpd-config-watch.sh
# ---------------------
# Detects and logs ANY change (edit / add / delete) to the Apache httpd
# configuration files. Run periodically by Monit via a "check program" block.
# On each run it compares the live config files against a saved baseline copy.
# If anything differs, it writes a timestamped diff to a log and refreshes
# the baseline so the next change is measured from the current state.

# --- What to watch ---------------------------------------------------------
# The main config file plus every *.conf under conf.d.
# (The glob expands to all matching files; missing matches are skipped below.)
LIVE=(/etc/httpd/conf/httpd.conf /etc/httpd/conf.d/*.conf)

# --- Where things live -----------------------------------------------------
BASE="/var/lib/httpd-config-monitor/baseline"   # saved copy = "last known good"
LOG="/var/log/httpd-config-changes.log"         # where change diffs are recorded
TS="$(date '+%a, %d %b %Y %H:%M:%S')"           # human-readable timestamp for the log entry

# --- Snapshot the current live config --------------------------------------
# Build a temporary mirror of the live files, preserving their full paths,
# so it can be compared cleanly against the baseline mirror.
TMP="$(mktemp -d)"                              # create a fresh temp directory
for f in "${LIVE[@]}"; do
    [ -e "$f" ] || continue                     # skip if the file doesn't exist (e.g. empty glob)
    mkdir -p "$TMP$(dirname "$f")"              # recreate the file's directory tree inside TMP
    cp -p "$f" "$TMP$f"                         # copy the file, preserving timestamps/permissions
done

# --- Compare current snapshot against the baseline -------------------------
mkdir -p "$BASE"                                # ensure baseline dir exists (first-ever run)
# diff -ruN: recursive, unified format, treats missing files as empty.
# This catches edits, newly added files, AND deleted files.
# The quiet test (>/dev/null) just asks "is there any difference?"
if ! diff -ruN "$BASE" "$TMP" >/dev/null 2>&1; then
    # A change was detected — record it.
    {
        echo "===== $TS ====="                  # header line with the time of detection
        diff -ruN "$BASE" "$TMP"                # the actual +/- changes
        echo                                    # blank line to separate log entries
    } >> "$LOG"

    # Promote the current snapshot to be the new baseline,
    # so the next run compares against this latest state.
    rm -rf "$BASE"; mv "$TMP" "$BASE"
else
    # No change — discard the temporary snapshot.
    rm -rf "$TMP"
fi
