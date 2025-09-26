#!/bin/bash

# Load the driver and assert that all 8 of the gpus were listed.
sudo modprobe amdgpu
$NUM_GPUS = $(sudo amd-smi | grep Graphics | wc -l)
if [ $NUM_GPUS -ne 8 ]; then
    echo "Error: only $NUM_GPUS out of 8 of the gpus were detected on node $(hostname)."
    exit 1
fi

echo "All 8 GPUs were loaded correctly!"