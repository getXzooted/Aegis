#!/bin/bash
# RUNTIME 01: Compile llama.cpp from source (ARM64 optimized, CURL stripped)

REPO="${AEGIS_RUNTIME_LLAMA_REPO:-https://github.com/ggml-org/llama.cpp.git}"
RUNTIME_DIR="${AEGIS_SYSTEM_RUNTIME_DIR:-$AEGIS_ROOT/runtime}"
AI_USER="${AEGIS_SYSTEM_USER:-aegis}"
BUILD_TMP="$(mktemp -d /tmp/aegis-llama-build.XXXXXX)"
trap 'rm -rf "$BUILD_TMP"' RETURN

if [[ -x "$RUNTIME_DIR/bin/llama-server" && -x "$RUNTIME_DIR/bin/llama-cli" && "${AEGIS_FORCE_REBUILD:-0}" != "1" ]]; then
    log_info "llama-server & llama-cli already compiled in $RUNTIME_DIR/bin (set AEGIS_FORCE_REBUILD=1 to rebuild)."
    return 0
fi

for cmd in git cmake; do
    command -v "$cmd" >/dev/null 2>&1 || { log_error "Missing required build tool: $cmd"; return 1; }
done

log_info "Cloning llama.cpp into $BUILD_TMP..."
git clone --depth 1 "$REPO" "$BUILD_TMP/src"

log_info "Compiling with -DLLAMA_CURL=OFF and ARM64 DOTPROD..."
cmake -S "$BUILD_TMP/src" -B "$BUILD_TMP/build" \
    -DCMAKE_BUILD_TYPE=Release \
    -DLLAMA_CURL=OFF \
    -DGGML_NATIVE=ON \
    -DGGML_ARM_DOTPROD=ON \
    -DGGML_LTO=ON \
    -DBUILD_SHARED_LIBS=OFF

cmake --build "$BUILD_TMP/build" --config Release --target llama-server llama-cli -j"$(nproc)"

for bin in llama-server llama-cli; do
    if [[ ! -f "$BUILD_TMP/build/bin/$bin" ]]; then
        log_error "Expected compiled binary missing: $BUILD_TMP/build/bin/$bin"
        return 1
    fi
    install -m 0750 -o root -g "$AI_USER" \
        "$BUILD_TMP/build/bin/$bin" "$RUNTIME_DIR/bin/$bin"
done

log_success "Offline llama-server & llama-cli installed to $RUNTIME_DIR/bin"