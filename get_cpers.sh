#!/bin/bash

if [ ! -d "$HOME/cluster_health_check/$(hostname)/cpers" ]; then
    mkdir -p "$HOME/cluster_health_check/$(hostname)/cpers"
fi
> "$HOME/cluster_health_check/$(hostname)/cpers/uncorrectable.json"
> "$HOME/cluster_health_check/$(hostname)/cpers/correctable.json"

amd-smi ras --cper --severity nonfatal-uncorrected fatal --file $HOME/cluster_health_check/$(hostname)/cpers/uncorrectable.json --json
amd-smi ras --cper --severity nonfatal-corrected --file $HOME/cluster_health_check/$(hostname)/cpers/correctable.json --json

if [ -s $HOME/cluster_health_check/$(hostname)/cpers/uncorrectable.json ]; then
    echo "ERROR: one or more cpers for UNCORRECTABLE errors have been dumped into the file: $HOME/cluster_health_check/$(hostname)/cpers_and_bad_pages/cpers/uncorrectable.json" >&2
    exit 1
fi

if [ -s $HOME/cluster_health_check/$(hostname)/cpers/correctable.json ]; then
    echo "WARNING: one or more cpers for correctable errors have been dumped into the file: $HOME/cluster_health_check/$(hostname)/cpers_and_bad_pages/cpers/uncorrectable.json" >&2
fi