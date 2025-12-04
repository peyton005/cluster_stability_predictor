#!/bin/bash
#SBATCH --nodes=1
#SBATCH --ntasks-per-node=1
#SBATCH --job-name=run_all_reduce
#SBATCH --output=outfile.out
#SBATCH --error=errfile.err

module load ompi ucx rccl
source $HOME/env.sh


export PATH=/opt/sre-tools/ompi/bin:$PATH
export LD_LIBRARY_PATH=/opt/sre-tools/ompi/lib:/opt/sre-tools/ucx/lib:/opt/sre-tools/rccl/lib:$LD_LIBRARY_PATH


# Validate tools on all nodes
echo "[INFO] Validating tools on nodes: $SLURM_NODELIST"

TOOLS=(/opt/sre-tools/perftest /opt/sre-tools/rccl /opt/sre-tools/rccl-tests /opt/sre-tools/scripts /opt/sre-tools/ucx)


for tool in "${TOOLS[@]}"; do
    srun -N $SLURM_NNODES bash -c "if [ -d $tool ] || [ -x $tool ]; then echo \"[OK] $tool available on \$(hostname)\"; else echo \"[FAIL] $tool missing on \$(hostname)\"; fi"
done



# Validate executables inside rccl-tests
BENCH=/opt/sre-tools/rccl-tests/build/all_reduce_perf
srun -N $SLURM_NNODES bash -c "if [ -x $BENCH ]; then echo \"[OK] rccl-tests benchmark executable found on \$(hostname)\"; else echo \"[FAIL] rccl-tests executable missing on \$(hostname)\"; fi"

echo "[INFO] Validation complete."

echo "Running rccl-tests all-reduce..."

# Path to rccl-tests binary
BENCH=$HOME/rccl-tests/build/all_reduce_perf

# Run benchmark across all GPUs on all nodes
srun $BENCH -b 8M -e 512M -f 2

