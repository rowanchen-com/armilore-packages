#!/usr/bin/env bash
# Compile the exact same recipes used by native installations.
set -euo pipefail
builders="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
catalog="${CATALOG_DIR:-$builders/../../armilore-appstore}"
export BUNDLE_LIBS="$builders/bundle-libs.sh"
export OUT_DIR="${OUT_DIR:-$PWD/out}"
: "${PRODUCT:?}" "${VERSION:?}" "${SOURCE_SHA256:?}" "${TARGET_ARCH:?}"
source "$catalog/apps/shared/scripts/build.sh"
recipe="$(source_recipe "$PRODUCT")"
[[ $recipe =~ ^shared/scripts/compile-[a-z0-9-]+\.sh$ && -f $catalog/apps/$recipe ]] || {
    echo "Missing or invalid catalog recipe for $PRODUCT" >&2
    exit 2
}
exec bash "$catalog/apps/$recipe"
