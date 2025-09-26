#!/bin/bash
#SBATCH --job-name=check_boot_health
#SBATCH --ntasks=8
#SBATCH --ntasks-per-node=1
#SBATCH --gpus-per-node=8
#SBATCH --gpus-per-task=8
#SBATCH --nodes=8

# Load the driver and assert that all 8 of the gpus were listed.
sudo modprobe amdgpu
$NUM_GPUS = $(sudo amd-smi | grep Graphics | wc -l)
if [ $NUM_GPUS -ne 8 ]; then
    echo "Error: only $NUM_GPUS out of 8 of the gpus were detected."
    exit 1
fi
