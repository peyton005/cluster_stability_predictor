#!/bin/bash
#SBATCH --job-name=gpu_nic_rdma_test
#SBATCH --nodes=4
#SBATCH --ntasks-per-node=1
#SBATCH --cpus-per-task=1
#SBATCH --time=01:00:00
#SBATCH --output=rdma_test_%j.out
#SBATCH --error=rdma_test_%j.err

# Load necessary modules
module load cuda
module load rdma-core

# Directory to store NIC info
NIC_DIR="$SLURM_SUBMIT_DIR/nic_info"
mkdir -p "$NIC_DIR"

# Get list of nodes
NODES=($(scontrol show hostnames $SLURM_JOB_NODELIST))
NUM_NODES=${#NODES[@]}

# Function to get GPU-NIC pairings
get_gpu_nic_pairs() {
    local node=$1
    ssh "$node" "nvidia-smi topo -m | grep 'GPU' | awk '{print \$2}'" > "$NIC_DIR/${node}_nics.txt"
}

# Step 1: Collect NIC info from each node
for node in "${NODES[@]}"; do
    echo "Collecting NIC info from $node..."
    get_gpu_nic_pairs "$node"
done

# Step 2: RDMA test between GPU-NIC pairs across nodes
for (( i=0; i<$NUM_NODES; i++ )); do
    NODE_A=${NODES[$i]}
    for gpu_a in $(cat "$NIC_DIR/${NODE_A}_nics.txt"); do
        for (( j=0; j<$NUM_NODES; j++ )); do
            if [ $i -eq $j ]; then continue; fi
            NODE_B=${NODES[$j]}
            for gpu_b in $(cat "$NIC_DIR/${NODE_B}_nics.txt"); do
                echo "Testing RDMA between $NODE_A:$gpu_a and $NODE_B:$gpu_b"

                # Launch server on NODE_A
                srun --nodes=1 --nodelist=$NODE_A --exclusive bash -c "
                    ib_write_bw -d $gpu_a --report_gbits &
                    echo \$! > server_pid.txt
                "

                sleep 2  # Give server time to start

                # Launch client on NODE_B
                srun --nodes=1 --nodelist=$NODE_B --exclusive bash -c "
                    SERVER_IP=\$(getent hosts $NODE_A | awk '{print \$1}')
                    ib_write_bw -d $gpu_b \$SERVER_IP --report_gbits
                "

                # Kill server process
                srun --nodes=1 --nodelist=$NODE_A --exclusive bash -c "
                    kill \$(cat server_pid.txt)
                    rm server_pid.txt
                "

                sleep 1
            done
        done
    done
done