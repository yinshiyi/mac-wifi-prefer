# mac-wifi-prefer

Make a Mac leave a fallback Wi-Fi network (such as a phone hotspot) and switch to a
preferred network as soon as the preferred one is in range.

## Why

macOS uses your saved-network order only when it *picks* a network to join. Once it is
connected to something that works, it stays there, even if a network higher in the list
comes into range. So if you joined your phone hotspot while away and then come home,
the Mac keeps using the hotspot until you switch by hand.

This script runs every few minutes and whenever the network changes (including after
the Mac wakes). If the Mac is on one of your fallback networks and a preferred network
is visible, it switches.

## How it works

1. Reads the current network. If it is not a fallback network, it exits (about 0.03 s of
   work, no scan).
2. If it is on a fallback network, it scans (`system_profiler SPAirPortDataType`, about
   6 s) and looks for a preferred network.
3. If one is in range, it tries `networksetup -setairportnetwork <device> <SSID>`.
4. If that fails, it turns Wi-Fi off and on, so macOS auto-join picks again. For this to
   land on the right network, the preferred network should be above the fallback in
   **System Settings → Wi-Fi → Advanced → Known Networks**.
5. If the Mac still is not on the preferred network, it logs that and waits 10 minutes
   before trying again.

Tested on macOS 14.5 (Sonoma). There, step 3 failed for a saved WPA2 network (error
-3900, or "Could not find network"), and step 4 did the switch, with Wi-Fi back within
a few seconds.

## Setup

1. Edit the two lists at the top of `wifi-prefer.sh`:

   ```zsh
   PREFERRED=("YourHomeWiFi")        # networks to move to; first one in range wins
   FALLBACK=("YourPhoneHotspot")     # only leave these networks
   ```

   Use the exact network names, as shown by
   `networksetup -listpreferredwirelessnetworks en0`.

2. Check what the script sees (never switches anything):

   ```zsh
   ./wifi-prefer.sh --check
   ```

3. Install it as a login agent (checks every 300 s by default):

   ```zsh
   ./install.sh          # or: ./install.sh 120  to check every 2 minutes
   ```

   Besides the timer, the agent also runs on every network change. It watches
   `/var/run/resolv.conf`, which macOS rewrites when you join or leave a network or the
   Mac wakes, so a switch after wake does not wait for the next timer tick.

   The agent runs the script from where you cloned it, so keep the folder in place.
   Changes to the lists take effect on the next run without reinstalling.

## Logs

```zsh
tail -f ~/Library/Logs/wifi-prefer.log     # switch attempts
cat ~/Library/Logs/wifi-prefer.lastrun     # when it last ran, and on which network
```

- `wifi-prefer.log` gets a line only when the script tries to switch. If it grows past
  200 KB, it is trimmed to the newest 1000 lines.
- `wifi-prefer.lastrun` is a single line, overwritten on every run, so it never grows.

## Uninstall

```zsh
./install.sh --uninstall
```

## Notes

- Battery: when you are not on a fallback network, each run only reads the current
  network name. On a fallback network, each run also does one Wi-Fi scan.
- Switching drops the connection for a few seconds.
- Folders under `~/Documents`, `~/Desktop` or `~/Downloads` may be blocked for launchd
  jobs by macOS privacy settings; clone somewhere else (for example `~/tools`).

## License

MIT, see `LICENSE`.
