#!/usr/bin/env bash
# Type-check the extension crate. stderr = cargo output, stdout = verdict.
set -euxo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

cargo check --manifest-path "$HERE/../Cargo.toml" 1>&2
echo "cargo check: OK"
