#!/usr/bin/env bash
# Called only by the publish job, after both native builds have passed.
set -euo pipefail

: "${GH_REPO:?}" "${GH_TOKEN:?}" "${TAG:?}" "${CATALOG_SHA:?}" "${SOURCE_SHA256:?}"
[[ $TAG == "pkg-$PRODUCT" || $TAG == "pkg-$PRODUCT-"* ]]
git check-ref-format "refs/tags/$TAG"
cd release
case "$PRODUCT" in
    nginx) prefix=nginx ;;
    php|mysql|mariadb|percona) prefix="$PRODUCT-$VERSION" ;;
    *) exit 2 ;;
esac
files=("$prefix-linux-amd64.tar.gz" "$prefix-linux-arm64.tar.gz" VERSION SHA256SUMS.txt)
sha256sum --strict -c SHA256SUMS.txt
title="Armilore $PRODUCT $VERSION · Linux amd64 / arm64"
baseline='AlmaLinux 9 (glibc 2.34)'
if [[ $PRODUCT =~ ^(mysql|mariadb|percona)$ ]]; then baseline='Ubuntu 24.04'; fi
notes="$(printf '%s baseline.\n\nCatalog: rowanchen-com/armilore-appstore@%s\n\nBuilders: %s@%s\n\nSource SHA-256: %s\n\nBuild: %s/%s/actions/runs/%s\n' \
    "$baseline" "$CATALOG_SHA" "$GH_REPO" "$GITHUB_SHA" "$SOURCE_SHA256" "$GITHUB_SERVER_URL" "$GH_REPO" "$GITHUB_RUN_ID")"

if ! gh release view "$TAG" >/dev/null; then
    gh release create "$TAG" --draft --target "$GITHUB_SHA" --title "$title" --notes "$notes"
fi
release_id="$(gh release view "$TAG" --json databaseId --jq .databaseId)"
[[ $release_id =~ ^[0-9]+$ ]]
api="repos/$GH_REPO/releases"
stamp="${GITHUB_RUN_ID}-${GITHUB_RUN_ATTEMPT}"
pending="pending-$stamp"
previous="previous-$stamp"

list_assets() {
    gh api "$api/$release_id/assets?per_page=100" --paginate --slurp | jq -ce 'add // []'
}
rename_asset() {
    gh api -X PATCH "$api/assets/$1" -f "name=$2" --silent
}
remove_asset() {
    gh api -X DELETE "$api/assets/$1" --silent || echo "::warning::Could not clean up release asset $1" >&2
}

declare -A new old
committed=0
finish() {
    local rc=$? f assets id
    trap - EXIT
    set +e
    if (( committed )); then
        for id in "${old[@]}"; do remove_asset "$id"; done
    else
        # Query the server again in case the last PATCH succeeded but its reply was lost.
        assets="$(list_assets)" || { echo "::error::Check $TAG for $stamp assets before retrying" >&2; exit 1; }
        for f in "${files[@]}"; do
            id="$(jq -r --arg n "$pending-$f" '.[] | select(.name == $n) | .id' <<< "$assets")"
            if [[ -n $id ]]; then
                remove_asset "$id"
            elif [[ -n ${new[$f]:-} ]]; then
                remove_asset "${new[$f]}"
            fi
            id="$(jq -r --arg n "$previous-$f" '.[] | select(.name == $n) | .id' <<< "$assets")"
            if [[ -n $id ]]; then
                rename_asset "$id" "$f" || echo "::error::Restore $previous-$f to $f on $TAG" >&2
            fi
        done
    fi
    exit "$rc"
}
trap finish EXIT
trap 'exit 143' TERM INT

# Upload to unique names first. A failed transfer must not remove a working release.
for f in "${files[@]}"; do ln "$f" "$pending-$f"; done
gh release upload "$TAG" "$pending-"*
assets="$(list_assets)"
for f in "${files[@]}"; do
    digest="$(sha256sum "$f")"
    new[$f]="$(jq -er --arg n "$pending-$f" --arg d "sha256:${digest%% *}" \
        '.[] | select(.name == $n and .state == "uploaded" and .digest == $d) | .id' <<< "$assets")"
    id="$(jq -r --arg n "$f" '.[] | select(.name == $n) | .id' <<< "$assets")"
    if [[ -n $id ]]; then old[$f]="$id"; fi
done

# Keep the previous generation available for rollback. Switch the checksum file last.
for f in "${files[@]}"; do
    if [[ -n ${old[$f]:-} ]]; then rename_asset "${old[$f]}" "$previous-$f"; fi
    rename_asset "${new[$f]}" "$f"
done
gh release edit "$TAG" --title "$title" --notes "$notes" --draft=false --latest=false
committed=1
printf 'Published [%s](%s/%s/releases/tag/%s)\n' "$TAG" "$GITHUB_SERVER_URL" "$GH_REPO" "$TAG" >> "$GITHUB_STEP_SUMMARY"
