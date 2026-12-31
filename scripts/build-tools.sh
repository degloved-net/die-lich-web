#!/usr/bin/env bash

if [ -z "${BASH_VERSION:-}" ]; then
    exec bash "$0" "$@"
fi

set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tools="$root/work/tools"
source="$tools/godot-4.4.1-stable"
for tool in curl tar git patch python3; do
    command -v "$tool" >/dev/null || { echo "missing tool: $tool" >&2; exit 1; }
done
mkdir -p "$tools/templates"

if [[ ! -d "$source" ]]; then
    curl -fL --retry 2 -o "$tools/godot.tar.gz" https://github.com/godotengine/godot/archive/refs/tags/4.4.1-stable.tar.gz
    tar -xzf "$tools/godot.tar.gz" -C "$tools"
    rm -- "$tools/godot.tar.gz"
    for patch in "$root/patches/engine/"*.patch; do
        patch -d "$source" -p1 < "$patch"
    done
fi
if [[ ! -d "$tools/emsdk" ]]; then
    git clone --depth 1 https://github.com/emscripten-core/emsdk.git "$tools/emsdk"
fi
"$tools/emsdk/emsdk" install 3.1.64
"$tools/emsdk/emsdk" activate 3.1.64 --embedded
source "$tools/emsdk/emsdk_env.sh"

if [[ ! -x "$tools/build-env/bin/scons" ]]; then
    python3 -m venv "$tools/build-env"
    "$tools/build-env/bin/pip" install scons==4.10.1
fi

flags=(platform=web target=template_release threads=no lto=full optimize=size debug_symbols=no
    disable_3d=yes deprecated=no openxr=no minizip=no graphite=no modules_enabled_by_default=no)
for module in freetype gdscript godot_physics_2d noise ogg regex svg text_server_adv vorbis webp; do
    flags+=("module_${module}_enabled=yes")
done

"$tools/build-env/bin/scons" -C "$source" -j "$(nproc)" "${flags[@]}"
cp -- "$source/bin/godot.web.template_release.wasm32.nothreads.zip" "$tools/templates/web_nothreads_release.zip"
echo "made $tools/templates/web_nothreads_release.zip"
