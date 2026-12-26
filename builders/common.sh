#!/usr/bin/env bash
# Compile the exact same recipes used by native installations.
set -euo pipefail
builders="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
catalog="${CATALOG_DIR:-$builders/../../armilore-appstore}"
export BUNDLE_LIBS="$builders/bundle-libs.sh"
export OUT_DIR="${OUT_DIR:-$PWD/out}"
recipe() {
    local path="$catalog/apps/shared/scripts/compile-$1.sh"
    [[ -f $path ]] || { echo "Missing catalog recipe: $path" >&2; exit 2; }
    bash "$path"
}
