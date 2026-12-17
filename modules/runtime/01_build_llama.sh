#!/bin/bash
# RUNTIME 01: Compile llama.cpp from source (ARM64 optimized, CURL stripped)

REPO="${AEGIS_RUNTIME_LLAMA_REPO:-https://github.com/ggml-org/llama.cpp.git}"
RUNTIME_DIR="${AEGIS_SYSTEM_RUNTIME_DIR:-/opt/aegis/runtime}"
BUILD_TMP="$(mktemp -d /tmp/aegis-llama-build.XXXXXX)"
trap 'rm -rf "$BUILD_TMP"' RETURN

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

install -m 0750 -o root -g "${AEGIS_SYSTEM_USER:-aegis}" \
    "$BUILD_TMP/build/bin/llama-server" "$RUNTIME_DIR/bin/llama-server"
install -m 0750 -o root -g "${AEGIS_SYSTEM_USER:-aegis}" \
    "$BUILD_TMP/build/bin/llama-cli" "$RUNTIME_DIR/bin/llama-cli"

log_success "Offline llama-server & llama-cli installed to $RUNTIME_DIR/bin"
