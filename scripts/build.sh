#!/usr/bin/env bash

if [ -z "${BASH_VERSION:-}" ]; then
    exec bash "$0" "$@"
fi

set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
template="$root/work/tools/templates/web_nothreads_release.zip"
source "$root/scripts/paths.sh"

fail() {
    echo "$*" >&2
    exit 1
}

[[ -f "$root/work/project/project.godot" ]] || fail 'missing work/project; run scripts/recover.sh first'
[[ -s "$template" ]] || fail 'missing web engine; run scripts/build-tools.sh first'
for tool in rsync ffmpeg jq node; do
    command -v "$tool" >/dev/null || fail "missing tool: $tool"
done
ask_path godot 'godot executable' "$(command -v godot || true)"
command -v "$godot" >/dev/null || fail 'godot executable not found'
[[ "$("$godot" --version)" == 4.4.1.* ]] || fail 'use godot 4.4.1'

project="$(mktemp -d "$root/work/export.XXXXXX")"
trap 'rm -rf -- "$project"' EXIT
rsync -a --exclude .git --exclude /test --exclude /test.tscn "$root/work/project/" "$project/"
sed -i "s#^custom_template/release=.*#custom_template/release=\"$template\"#" "$project/export_presets.cfg"

encode() {
    local file="$1"
    shift
    ffmpeg -nostdin -v error -y -i "$file" -map_metadata -1 "$@" "$file.new.${file##*.}"
    mv -- "$file.new.${file##*.}" "$file"
}

encode_all() {
    local name="$1" file quality
    while IFS= read -r -d '' file; do
        while (( $(jobs -rp | wc -l) >= $(nproc) )); do wait -n; done
        if [[ "$name" == web-lite ]]; then
            encode "$file" -af volume=0 -ac 1 -ar 8000 &
        elif [[ "$file" == *.ogg ]]; then
            quality=4
            if [[ "$file" == */audio/music/* ]]; then quality=2; fi
            encode "$file" -c:a libvorbis -q:a "$quality" &
        fi
    done < <(find "$project" -type f \( -name '*.ogg' -o -name '*.wav' \) -print0)
    wait
    find "$project/.godot/imported" -type f \( -name '*.oggvorbisstr' -o -name '*.sample' -o -name '*.ogg-*.md5' -o -name '*.wav-*.md5' \) -delete
}

add_loading_screen() {
    local name found art=()
    for name in library_hero.jpg logo.png; do
        found="$(find -L "$HOME/.steam/steam/appcache/librarycache/3415570" "$HOME/.local/share/Steam/appcache/librarycache/3415570" -name "$name" -print -quit 2>/dev/null || true)"
        if [[ -z "$found" ]]; then echo "note: steam has no $name for the loading screen"; fi
        art+=("$found")
    done
    node "$root/scripts/loading-screen.mjs" "$1" 'Die For The Lich' '#e8202a' '#10040a' "${art[@]}"
}

run_godot() {
    local log="$1"
    shift
    "$godot" --headless --path "$project" "$@" 2>&1 | tee "$log"
    if grep -E '^SCRIPT ERROR:|^ERROR:' "$log" | grep -vE '^ERROR: ([0-9]+ (resources still in use|RID allocations)|Pages in use exist)'; then
        fail "godot failed; see $log"
    fi
}

run_godot "$root/work/import.log" --import
run_godot "$root/work/noise.log" --script "$root/scripts/bake-noise.gd"

for name in web web-lite; do
    output="$root/build/$name"
    encode_all "$name"
    rm -rf -- "$output"
    mkdir -p "$output"
    run_godot "$root/work/$name.log" --rendering-method gl_compatibility --export-release web "$output/index.html"
    for file in index.html index.pck index.wasm; do
        [[ -s "$output/$file" ]] || fail "missing export: $output/$file"
    done
    add_loading_screen "$output/index.html"
    echo "exported $output"
done

bash "$root/scripts/single-file.sh"
du -sh "$root/build"/*
