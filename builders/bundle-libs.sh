#!/usr/bin/env bash
# Keep the host's loader and glibc together. Carry the remaining linked libraries,
# including libcrypt and the C++ runtime, under the runtime's private lib directory.
set -euo pipefail
export LC_ALL=C
unset LD_LIBRARY_PATH LD_PRELOAD

stage="$(realpath -e "${1:?Usage: bundle-libs.sh <stage_dir>}")"
[[ $stage != / && ( -d $stage/bin || -d $stage/sbin ) ]] || exit 2
lib_dir="$stage/lib"
[[ ! -L $lib_dir ]] || exit 2
mkdir -p "$lib_dir"

is_glibc() {
    case "$1" in
        ld-linux*.so*|libc.so.*|libm.so.*|libdl.so.*|librt.so.*|libmvec.so.*|\
        libpthread.so.*|libresolv.so.*|libutil.so.*|libanl.so.*|libnss_files.so.*|libnss_dns.so.*) return 0 ;;
        *) return 1 ;;
    esac
}

readonly glibc_limit=GLIBC_2.34
readonly glibc_pattern='GLIBC_[0-9]+\.[0-9]+(\.[0-9]+)?'

report_glibc_overruns() {
    local file info version
    for file in "$@"; do
        info="$(readelf --version-info -- "$file")"
        # Sort the ceiling alongside the required versions, then report only newer ones.
        while IFS= read -r version; do
            printf '%s requires %s (limit %s)\n' "$file" "$version" "$glibc_limit"
            readelf --dyn-syms --wide -- "$file" | awk -v version="$version" '
                $7 == "UND" {
                    split($8, symbol, "@")
                    if (symbol[2] == version) print "  " $8
                }'
        done < <(
            { echo "$glibc_limit"; grep -oE "$glibc_pattern" <<< "$info"; } |
                sort -Vu | awk -v limit="$glibc_limit" 'above {print} $0 == limit {above = 1}'
        )
    done >&2
}

dependencies() {
    local output
    if ! output="$(ldd "$1" 2>&1)" || [[ $output == *"not found"* ]]; then
        printf 'Unresolved dependencies for %s\n%s\n' "$1" "$output" >&2
        # The container's loader can reject a newer symbol before bundling starts.
        if [[ $output == *GLIBC_* ]]; then
            local -a resolved
            mapfile -t resolved < <(awk '$2 == "=>" && $3 ~ /^\// {print $3}' <<< "$output")
            report_glibc_overruns "$1" "${resolved[@]}"
        fi
        return 1
    fi
    # ldd resolves the full transitive graph. Preserve the requested SONAME.
    awk '$2 == "=>" && $3 ~ /^\// {print $1, $3}' <<< "$output"
}

# Include versioned clients, native extensions, plugins and private libraries.
# Ignore scripts, archives and statically linked tools. Collect the list before
# copying anything so find cannot race the growing lib directory.
targets=()
while IFS= read -r -d '' file; do
    [[ $(file -b -- "$file") == ELF* ]] || continue
    dynamic="$(readelf -d -- "$file")"
    [[ $dynamic == *'(NEEDED)'* ]] || continue
    # An absolute build-time dependency bypasses the runtime search path.
    if grep -Eq '\(NEEDED\).*\[[^]]*/' <<< "$dynamic"; then
        echo "Non-relocatable dependency in $file" >&2
        exit 1
    fi
    targets+=("$file")
done < <(find "$stage" -type f \( -path "$stage/bin/*" -o -path "$stage/sbin/*" \
    -o -path "$stage/modules/*.so*" -o -path "$stage/lib/*.so*" \) -print0)
(( ${#targets[@]} > 0 )) || { echo "No runtime executables in $stage" >&2; exit 1; }

set_runtime_path() {
    local file="$1" rel path
    rel="$(realpath --relative-to="$(dirname "$file")" "$lib_dir")"
    path='$ORIGIN'
    if [[ $rel != . ]]; then path+="/$rel"; fi
    # Preserve sibling library lookups inside nested plugin directories.
    if [[ $file == "$lib_dir/"* && $rel != . ]]; then path="\$ORIGIN:$path"; fi
    if [[ -d $lib_dir/private && $file != "$lib_dir/private/"* ]]; then
        path+=":\$ORIGIN/$rel/private"
    fi
    patchelf --force-rpath --set-rpath "$path" "$file"
}

# Resolve staged dependencies before consulting host directories, even if the
# upstream install has stripped its build RPATH.
for file in "${targets[@]}"; do
    set_runtime_path "$file"
done
libraries=()
for file in "${targets[@]}"; do
    deps="$(dependencies "$file")"
    while read -r name src; do
        [[ -n $name ]] || continue
        is_glibc "$name" && continue
        [[ $name != */* && $name != . && $name != .. && -f $src ]] || exit 1
        [[ $(realpath -e "$src") == "$lib_dir/"* ]] && continue
        if [[ -e $lib_dir/$name || -L $lib_dir/$name ]]; then
            [[ $(realpath -e "$lib_dir/$name") == "$lib_dir/"* ]] || exit 1
            cmp -- "$src" "$lib_dir/$name"
        else
            install -m 755 -- "$src" "$lib_dir/$name"
            libraries+=("$lib_dir/$name")
        fi
    done <<< "$deps"
done
for file in "${libraries[@]}"; do
    set_runtime_path "$file"
done

# Newer symbols in a bundled dependency would still require a newer host libc.
highest="$(readelf --version-info -- "${targets[@]}" "${libraries[@]}" \
    | grep -oE "$glibc_pattern" | sort -Vu | tail -n 1)"
echo "Required glibc: $highest"
if ! printf '%s\n' "$highest" "$glibc_limit" | sort -V -C; then
    report_glibc_overruns "${targets[@]}" "${libraries[@]}"
    exit 1
fi

# Check every library as well as each entry point with no loader overrides.
for file in "${targets[@]}" "${libraries[@]}"; do
    deps="$(dependencies "$file")"
    while read -r name src; do
        [[ -n $name ]] || continue
        is_glibc "$name" && continue
        if [[ $(realpath -e "$src") != "$lib_dir/"* ]]; then
            echo "$file still loads $name from $src" >&2
            exit 1
        fi
    done <<< "$deps"
done
# Record the verified ABI ceiling inside the checksummed archive.
[[ ! -L $lib_dir/.armilore-glibc ]] || exit 1
printf '%s\n' "$glibc_limit" > "$lib_dir/.armilore-glibc"
echo "Bundled ${#libraries[@]} libraries for ${#targets[@]} ELF files"
