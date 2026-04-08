#!/usr/bin/env bash
set -euo pipefail

# Restore the display layout captured on 2026-04-08.
# Serial screen IDs are used because they are more stable for identical monitors.
/opt/homebrew/bin/displayplacer \
  "id:s858994517 res:2560x1440 hz:144 color_depth:8 enabled:true scaling:on origin:(0,0) degree:0" \
  "id:s875574357 res:2560x1440 hz:144 color_depth:8 enabled:true scaling:on origin:(2560,0) degree:0"
