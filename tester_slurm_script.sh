#!/bin/bash
#SBATCH --nodes=2
#SBATCH --ntasks-per-node=2
#SBATCH --job-name=rochpl-build-run
#SBATCH --output=rochpl_job.out
#SBATCH --error=rochpl_job.err


export NODE_TYPE=MI350
export RANKS_PER_NODE=2
module load ompi perftest rccl rccl-tests scripts ucc ucx


echo "======================================"
echo "Job running on nodes:"
scontrol show hostnames $SLURM_NODELIST
echo "======================================"

echo "Step 0: remove previous directories sequentially on all nodes..."
for node in $(scontrol show hostnames $SLURM_NODELIST); do
    echo "Running remove.sh on $node"
    srun --nodes=1 --nodelist=$node bash remove_mpi_rccl.sh
done


echo "Step 1: Building OpenMPI sequentially on all nodes..."
for node in $(scontrol show hostnames $SLURM_NODELIST); do
    echo "Running build_ompi.sh on $node"
    srun --nodes=1 --nodelist=$node bash build_ucx_mpich_rccl_rccltests.sh
done

echo "Step 2: Installing rocHPL on all nodes..."
srun --ntasks=$SLURM_NNODES bash install_rocHPL.sh

echo "disabling ACS"
srun --ntasks=$SLURM_NNODES sudo disable_acs.sh

MASTER_NODE=$(scontrol show hostnames $SLURM_NODELIST | head -n 1)
echo "Step 3: Running rocHPL benchmark from master node: $MASTER_NODE"
srun --nodes=1 --nodelist=$MASTER_NODE python rochpl_run.py



