#!/usr/bin/env bash
# Build the native screenshot helper, independently of any running servers.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
OUTPUT="$ROOT/.build/studio-importer"
PYTHON_VERSION=3.12.13
REQUIREMENTS=prototypes/workbench/importer-requirements.txt
SOURCES=(
    prototypes/workbench/studio_importer.py
    prototypes/workbench/providers.py
    prototypes/auto-study/build.py
    prototypes/auto-study/generate.py
    prototypes/recolor-study/probe.py
)

mkdir -p "$OUTPUT"
FINGERPRINT="$(
    {
        printf '%s\n' "$PYTHON_VERSION" "$(uname -m)"
        shasum -a 256 scripts/build-studio-importer.sh "$REQUIREMENTS" "${SOURCES[@]}"
    } | shasum -a 256 | cut -d ' ' -f 1
)"
if [[ -x "$OUTPUT/StudioImporter" && -x "$OUTPUT/env/bin/python" && -f "$OUTPUT/fingerprint" ]] &&
   [[ "$(cat "$OUTPUT/fingerprint")" == "$FINGERPRINT" ]]; then
    echo "StudioImporter is up to date."
    exit 0
fi

export UV_PYTHON_PREFERENCE=only-managed
ENVIRONMENT="$OUTPUT/env"
if [[ ! -x "$ENVIRONMENT/bin/python" ]] ||
   [[ "$("$ENVIRONMENT/bin/python" -c 'import platform; print(platform.python_version())')" != "$PYTHON_VERSION" ]]; then
    uv venv --clear --python "$PYTHON_VERSION" "$ENVIRONMENT"
fi
uv pip sync --python "$ENVIRONMENT/bin/python" --only-binary :all: --strict \
    --default-index https://pypi.org/simple "$REQUIREMENTS"

# Stage only the runtime modules and use auto-study's build.py, not
# workbench/build.py (which generates the static HTML document).
mkdir -p "$OUTPUT/source" "$OUTPUT/dist" "$OUTPUT/work"
cp "${SOURCES[@]}" "$OUTPUT/source/"
"$ENVIRONMENT/bin/python" -m PyInstaller --clean --noconfirm --onefile --name StudioImporter \
    --hidden-import scipy._external.array_api_compat.numpy.fft \
    --distpath "$OUTPUT/dist" --workpath "$OUTPUT/work" --specpath "$OUTPUT" \
    "$OUTPUT/source/studio_importer.py"
mv -f "$OUTPUT/dist/StudioImporter" "$OUTPUT/StudioImporter"
printf '%s\n' "$FINGERPRINT" > "$OUTPUT/fingerprint"
