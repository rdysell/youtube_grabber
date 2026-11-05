#!/bin/bash
# YouTube VJ batch with audio (see make youtube-vj-audio).
export VJ_WITH_AUDIO=1
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
exec "${SCRIPT_DIR}/vj-download-all.sh"
