#!/usr/bin/env bash
# Usage: scripts/run-streaming-summarization.sh
set -euo pipefail
ARGFILE="$("$(dirname "$0")/jvm-args.sh")"
CMD=(java
    "@$ARGFILE"
    -jar demos/streaming-summarization/target/quarkus-app/quarkus-run.jar)
echo "${CMD[*]}"
"${CMD[@]}"
