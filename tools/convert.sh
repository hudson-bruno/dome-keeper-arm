#!/bin/bash
# The converter for Linux; the settings are described in convert.py. Usage: convert.sh [domekeeper.pck] [output.pck]
exec python3 "$(dirname "$0")/convert.py" "$@"
