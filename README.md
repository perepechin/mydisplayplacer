# Displayplacer Setup

Install displayplacer:

```bash
brew install displayplacer
```

This directory contains a saved snapshot of your current monitor arrangement and a ready-to-run command for restoring it with `displayplacer`.

Because your two Dell monitors are identical and macOS may swap their persistent IDs after sleep or reconnect, the saved restore command in this project uses each monitor's unique serial screen ID.

It also includes an optional background agent that automatically restores the layout after login, system wake, or either Dell display reconnecting.

## Files

- `saved-display-layout.txt`: saved output summary from `displayplacer list`, including the exact restore command.
- `restore-display-layout.sh`: executable shell script that restores the saved layout.
- `display-layout-restorer`: a small Swift executable built from `Sources/DisplayLayoutRestorer`; it listens for public macOS wake and display-reconfiguration notifications.
- `install-launch-agent.sh`: builds and installs the watcher as a per-user LaunchAgent.
- `uninstall-launch-agent.sh`: stops and removes the LaunchAgent while retaining its log.

## Restore the saved layout

Run:

```bash
./restore-display-layout.sh
```

Or, after reloading your shell config, use the shortcut command:

```bash
restore-displays
```

This script uses the installed binary at:

```bash
/opt/homebrew/bin/displayplacer
```

## Restore automatically after wake or reconnect

Install and start the per-user background agent:

```bash
./install-launch-agent.sh
```

The installer builds the Swift watcher, copies it and the current restore script into:

```text
~/Library/Application Support/MyDisplayPlacer
```

The agent uses Apple's public `CGDisplayRegisterReconfigurationCallback` and `NSWorkspace.didWakeNotification` APIs. It waits for both saved Dell serial IDs to be online, debounces reconnect events for three seconds, and retries while the displays finish waking. It then invokes `displayplacer` through the copied restore script.

The agent reacts to login/startup, wake, and display add/enable events. It does not fight intentional resolution or position changes made while the displays remain connected. Its own display changes are suppressed to prevent a restore loop.

View its activity log:

```bash
tail -f "$HOME/Library/Application Support/MyDisplayPlacer/display-layout-restorer.log"
```

To stop and uninstall it:

```bash
./uninstall-launch-agent.sh
```

The installed restore script is a copy. After changing `restore-display-layout.sh`, run `./install-launch-agent.sh` again to deploy the new profile.

### API boundary

macOS publicly exposes display enumeration, reconfiguration callbacks, display modes, origins, and mirroring through Core Graphics. It does not publicly expose the enable/disable operation corresponding to Control Center's **Stop Extending** action. `displayplacer` supplies that final capability through a private WindowServer API, so a future macOS update could require a `displayplacer` update.

## Direct restore command

If you prefer to run the command directly instead of using the script, use:

```bash
/opt/homebrew/bin/displayplacer "id:s858994517 res:2560x1440 hz:144 color_depth:8 enabled:true scaling:on origin:(0,0) degree:0" "id:s875574357 res:2560x1440 hz:144 color_depth:8 enabled:true scaling:on origin:(2560,0) degree:0"
```

## Saved layout details

- Main display serial ID: `s858994517` at `(0,0)`
- Second display serial ID: `s875574357` at `(2560,0)`
- Both displays: `2560x1440`, `144Hz`, scaling enabled

## Why serial IDs

`displayplacer --help` recommends serial screen IDs when they are unique across all monitors. In your setup they are unique, so they are a better fit than persistent IDs for restoring the correct left/right mapping on two identical displays.

If you ever need an alternate approach, the current contextual IDs are:

- Main display: `2`
- Second display: `1`

## Update the saved layout later

If you change your monitor arrangement and want to save a new one:

```bash
displayplacer list
```

Then replace the stored command in:

- `saved-display-layout.txt`
- `restore-display-layout.sh`

If the monitor hardware changes, re-run `displayplacer list` and update the serial IDs in those files.
