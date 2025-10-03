#!/bin/bash

NODES=($(scontrol show hostname $SLURM_JOB_NODELIST))
GPUS_PER_NODE=8
declare -A hip_id_to_nic=(
    [0]="benic7p1"
    [1]="benic8p1"
    [2]="benic6p1"
    [3]="benic5p1"
    [4]="benic3p1"
    [5]="benic4p1"
    [6]="benic2p1"
    [7]="benic1p1"
)
#NICS=("mlx5_0" "mlx5_1")
MESSAGE_SIZE=1048576
UCX_TEST="ucx_perftest"
LOGFILE="$HOME/cluster_health_check/ucx_cluster_gpu_ping.log"

echo "UCX GPU-to-GPU Ping Test Log" > $LOGFILE
echo "=============================" >> $LOGFILE

for SRC_NODE in "${NODES[@]}"; do
  for SRC_GPU in $(seq 0 $((GPUS_PER_NODE - 1))); do
    for DST_NODE in "${NODES[@]}"; do
      for DST_GPU in $(seq 0 $((GPUS_PER_NODE - 1))); do
        if [[ "$SRC_NODE" == "$DST_NODE" && "$SRC_GPU" == "$DST_GPU" ]]; then
          continue
        fi

        for NIC in "${NICS[@]}"; do
          echo "Testing GPU $SRC_GPU@$SRC_NODE -> GPU $DST_GPU@$DST_NODE via NIC $NIC" | tee -a $LOGFILE

          # Launch receiver on destination node
          srun --nodes=1 --nodelist=$DST_NODE --gres=gpu:1 --cpus-per-task=2 \
            bash -c "HIP_VISIBLE_DEVICES=$DST_GPU $UCX_TEST -t recv -m gpu -s $MESSAGE_SIZE -d $NIC" &

          sleep 2  # Give receiver time to start

          # Launch sender on source node
          srun --nodes=1 --nodelist=$SRC_NODE --gres=gpu:1 --cpus-per-task=2 \
            bash -c "HIP_VISIBLE_DEVICES=$SRC_GPU $UCX_TEST -t send -m gpu -s $MESSAGE_SIZE -d $NIC $DST_NODE" | tee -a $LOGFILE
          wait
          echo "----------------------------------------" >> $LOGFILE
        done
      done
    done