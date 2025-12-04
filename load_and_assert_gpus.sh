#!/bin/bash

# Load the driver and assert that all 8 of the gpus were listed.
sudo modprobe amdgpu
NUM_GPUS=$(sudo amd-smi | grep Instinct | wc -l)
if [ $NUM_GPUS -ne 8 ]; then
    echo "ERROR: only $NUM_GPUS out of 8 of the gpus were detected on node $(hostname)." >&2
    exit 1
fi

echo "All 8 GPUs were loaded correctly!" >&1

