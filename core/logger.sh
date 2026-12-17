#!/bin/bash
# CORE: Standardized Logging Interface

log_step()    { echo -e "\n\033[1;34m[STEP]\033[0m $*"; }
log_info()    { echo -e "\033[0;36m[INFO]\033[0m $*"; }
log_success() { echo -e "\033[0;32m[ OK ]\033[0m $*"; }
log_warning() { echo -e "\033[1;33m[WARN]\033[0m $*"; }
log_error()   { echo -e "\033[0;31m[ERR ]\033[0m $*" >&2; }
