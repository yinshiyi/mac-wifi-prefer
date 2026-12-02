#!/bin/zsh
# install.sh: run wifi-prefer.sh as a launchd login agent, every N seconds and on
# every network change (it watches /var/run/resolv.conf, which macOS rewrites when the
# network changes, including after wake).
#
#   ./install.sh              install (default: every 300 s)
#   ./install.sh 120          install, check every 120 s
#   ./install.sh --uninstall  remove the agent
set -e

LABEL=local.wifi-prefer
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
SCRIPT="${0:A:h}/wifi-prefer.sh"
DOMAIN="gui/$(id -u)"

if [[ $1 == --uninstall ]]; then
  launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
  rm -f "$PLIST"
  echo "removed $LABEL"
  exit 0
fi

INTERVAL=${1:-300}
[[ $INTERVAL == <-> ]] || { echo "interval must be a number of seconds" >&2; exit 1; }

chmod +x "$SCRIPT"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/zsh</string>
        <string>$SCRIPT</string>
    </array>
    <key>StartInterval</key>
    <integer>$INTERVAL</integer>
    <key>WatchPaths</key>
    <array>
        <string>/var/run/resolv.conf</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>StandardErrorPath</key>
    <string>$HOME/Library/Logs/wifi-prefer.err</string>
</dict>
</plist>
EOF
plutil -lint "$PLIST" >/dev/null

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
launchctl bootstrap "$DOMAIN" "$PLIST"
echo "installed $LABEL: runs $SCRIPT every $INTERVAL s and on network changes"
echo "log: ~/Library/Logs/wifi-prefer.log   last run: ~/Library/Logs/wifi-prefer.lastrun"
