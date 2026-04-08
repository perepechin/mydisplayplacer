# Displayplacer Setup

Install displayplacer:

```bash
brew install displayplacer
```

This directory contains a saved snapshot of your current monitor arrangement and a ready-to-run command for restoring it with `displayplacer`.

Because your two Dell monitors are identical and macOS may swap their persistent IDs after sleep or reconnect, the saved restore command in this project uses each monitor's unique serial screen ID.

## Files

- `saved-display-layout.txt`: saved output summary from `displayplacer list`, including the exact restore command.
- `restore-display-layout.sh`: executable shell script that restores the saved layout.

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
