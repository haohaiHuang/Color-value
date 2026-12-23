#!/bin/bash
set -euo pipefail

if [[ $# != 1 ]]; then
    echo "Usage: $0 /path/to/Studio.app" >&2
    exit 1
fi
app="$1"
source_dir="$(cd "$(dirname "$0")" && pwd)"
cache="$(cd "$source_dir/../../.." && pwd)/.build/sam"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

mkdir -p "$cache/models" "$app/Contents/Helpers" "$app/Contents/Frameworks" "$app/Contents/Resources/SAM"

verify() {
    echo "$2  $1" | shasum -a 256 -c - >/dev/null
}
fetch() {
    local dst="$1" expected="$2" url="$3"
    if [[ -f "$dst" ]] && verify "$dst" "$expected"; then
        return
    fi
    curl -fsSL --retry 2 --max-time 240 "$url" -o "$dst.part"
    verify "$dst.part" "$expected"
    mv "$dst.part" "$dst"
}

version="onnxruntime-osx-arm64-1.32.0"
archive="$cache/$version.tgz"
fetch "$archive" 8ddca23f532b9d4fbb279ba9b08dab6c0ac94fdc9aec2eb44a1db7049216c043 \
    "https://github.com/microsoft/onnxruntime/releases/download/v1.32.0/$version.tgz"
tar xzf "$archive" -C "$cache" "$version/include" "$version/lib/libonnxruntime.1.32.0.dylib" \
    "$version/LICENSE" "$version/ThirdPartyNotices.txt"
ort="$cache/$version"

base="https://huggingface.co/onnx-community/sam2.1-hiera-tiny-ONNX/resolve/b9034919d2d898944252ac8984061e0efa48ed21/onnx"
models="$app/Contents/Resources/SAM"
model() {
    fetch "$cache/models/$1" "$2" "$base/$1"
    cp "$cache/models/$1" "$models/$1"
}
model vision_encoder.onnx 4f30aacd3aaefbca81a0b7fe4c1fc96345570ea0a6f80ced599493d1b3be2e8c
model vision_encoder.onnx_data e83df9866a5afe68ea7f0f721f18f65137fc3acbf0da1c74e946d363e09c69cc
model prompt_encoder_mask_decoder.onnx 874414704c5d686db7d206a35f6e15d26563d50c8c4468fccc6739bd7e491dcf
model prompt_encoder_mask_decoder.onnx_data e9874d900dd4134ed60eab1e97910327c2419e0b2954485d8fd6e7f1a1470f47
cp "$source_dir/SAM-LICENSE.txt" "$source_dir/ATTRIBUTION.txt" "$models/"
cp "$ort/LICENSE" "$models/ONNXRuntime-LICENSE.txt"
cp "$ort/ThirdPartyNotices.txt" "$models/ONNXRuntime-ThirdPartyNotices.txt"

# The published dylib's install name is @rpath/libonnxruntime.1.dylib.
# Embed exactly that file and link via the helper's own location.
dylib="$app/Contents/Frameworks/libonnxruntime.1.dylib"
helper="$app/Contents/Helpers/StudioSegmenter"
cp "$ort/lib/libonnxruntime.1.32.0.dylib" "$dylib"
xcrun clang++ -arch arm64 -mmacosx-version-min=15.2 -std=c++17 -O2 -Wall -Wextra \
    -isystem "$ort/include" "$source_dir/StudioSegmenter.cpp" \
    "$dylib" -Wl,-rpath,@executable_path/../Frameworks -o "$helper"
codesign --force --sign "ColorValue Dev" "$dylib"
codesign --force --sign "ColorValue Dev" "$helper"
codesign --verify --strict "$dylib"
codesign --verify --strict "$helper"
