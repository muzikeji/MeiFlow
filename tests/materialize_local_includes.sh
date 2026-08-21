#!/bin/sh
set -eu

if [ "$#" -ne 1 ]; then
    echo "usage: $0 source-file" >&2
    exit 2
fi

MF_MATERIALIZE_SOURCE=$1
MF_MATERIALIZE_DIRECTORY=$(dirname "$MF_MATERIALIZE_SOURCE")

while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
        '#include "'*.inc'"')
            include_name=${line#'#include "'}
            include_name=${include_name%'"'}
            sed -n 'p' "$MF_MATERIALIZE_DIRECTORY/$include_name"
            ;;
        *)
            printf '%s\n' "$line"
            ;;
    esac
done < "$MF_MATERIALIZE_SOURCE"
