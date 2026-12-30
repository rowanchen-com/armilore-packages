#!/usr/bin/env bash
# Keep the host's loader and glibc together. Carry the remaining linked libraries,
# including libcrypt and the C++ runtime, under the runtime's private lib directory.
set -euo pipefail
export LC_ALL=C
unset LD_LIBRARY_PATH LD_PRELOAD

stage="$(realpath -e "${1:?Usage: bundle-libs.sh <stage_dir>}")"
[[ $stage != / && -d $stage/sbin ]] || exit 2
lib_dir="$stage/lib"
mkdir -p "$lib_dir"

is_glibc() {
    case "$1" in
        ld-linux*.so*|libc.so.*|libm.so.*|libdl.so.*|librt.so.*|libmvec.so.*|\
        libpthread.so.*|libresolv.so.*|libutil.so.*|libanl.so.*|libnss_*.so*) return 0 ;;
        *) return 1 ;;
    esac
}

dependencies() {
    local output
    output="$(ldd "$1")" || return 1
    if [[ $output == *"not found"* ]]; then
        printf 'Unresolved dependencies for %s\n%s\n' "$1" "$output" >&2
        return 1
    fi
    # ldd resolves the full transitive graph. Preserve the requested SONAME.
    awk '$2 == "=>" && $3 ~ /^\// {print $1, $3}' <<< "$output"
}

targets=()
while IFS= read -r -d '' file; do
    [[ $(file -b "$file") == ELF* ]] || continue
    targets+=("$file")
    deps="$(dependencies "$file")"
    while read -r name src; do
        [[ -n $name ]] || continue
        is_glibc "$name" && continue
        [[ $name != */* && $name != . && $name != .. && -f $src ]]
        if [[ -e $lib_dir/$name ]]; then
            cmp -- "$src" "$lib_dir/$name"
        else
            install -m 755 "$src" "$lib_dir/$name"
        fi
    done <<< "$deps"
done < <(find "$stage" -type f \( -path "$stage/bin/*" -o -path "$stage/sbin/*" \
    -o -path "$stage/modules/*.so" -o -path "$stage/lib/php/extensions/*.so" \) -print0)
(( ${#targets[@]} > 0 )) || { echo "No runtime executables in $stage" >&2; exit 1; }

shopt -s nullglob
libraries=("$lib_dir"/*.so*)
for file in "${targets[@]}" "${libraries[@]}"; do
    rel="$(realpath --relative-to="$(dirname "$file")" "$lib_dir")"
    path='$ORIGIN'
    if [[ $rel != . ]]; then path+="/$rel"; fi
    patchelf --force-rpath --set-rpath "$path" "$file"
done

# Newer symbols in a bundled dependency would still require a newer host libc.
highest="$(readelf --version-info "${targets[@]}" "${libraries[@]}" \
    | grep -oE 'GLIBC_[0-9]+\.[0-9]+(\.[0-9]+)?' | sort -Vu | tail -n 1)"
echo "Required glibc: $highest"
printf '%s\n' "$highest" GLIBC_2.34 | sort -V -C

# Check where each dependency will load after installation.
for file in "${targets[@]}"; do
    deps="$(dependencies "$file")"
    while read -r name src; do
        [[ -n $name ]] || continue
        is_glibc "$name" && continue
        if [[ $(realpath -e "$src") != "$lib_dir/$name" ]]; then
            echo "$file still loads $name from $src" >&2
            exit 1
        fi
    done <<< "$deps"
done
echo "Bundled ${#libraries[@]} libraries for ${#targets[@]} ELF files"
