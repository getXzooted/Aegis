#!/bin/bash
# CORE: Aegis Environment Loader

export AEGIS_ROOT="${AEGIS_ROOT:-/opt/aegis}"
export CONFIG_DIR="$AEGIS_ROOT/config"
export CORE_DIR="$AEGIS_ROOT/core"
export LIB_DIR="$AEGIS_ROOT/lib"
export MODULES_DIR="$AEGIS_ROOT/modules"
export TEMPLATES_DIR="$CONFIG_DIR/templates"

for core_file in logger.sh config_parser.sh runner.sh; do
    if [[ -f "$CORE_DIR/$core_file" ]]; then
        source "$CORE_DIR/$core_file"
    else
        echo "CRITICAL: Missing core module $CORE_DIR/$core_file"
        exit 1
    fi
done

load_config
