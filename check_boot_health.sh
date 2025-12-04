#!/usr/bin/env bash

#SBATCH --job-name=check_boot_health
#SBATCH --output=output.log
#SBATCH --error=error.log
#SBATCH --partition=32nodexgmi36
#SBATCH --nodes=1

set -Eeuo pipefail

ALL_TESTS=(load_and_assert_gpus pci_link_check get_UCEs get_cpers get_bad_pages ping d2h h2d bidi allreduce coralgemm babelstream rochpl)


# -----------------------------
# Help / Usage
# -----------------------------
print_help() {
  local script
  script="$(basename "$0")"
  cat <<'EOF'
check_boot_health.sh — Run cluster health checks and quick performance probes via Slurm.

USAGE
  check_boot_health.sh [OPTIONS]

DESCRIPTION
  Runs a suite of health and performance tests across the Slurm cluster.
  If called with no options, ALL available tests are executed.

OPTIONS
  -t, --tests <LIST>   Comma- or space-separated list of tests to run.
                       Examples: --tests ping,d2h   |   -t "bidi pci_link_check all_reduce"

  -h, --help           Show this help and exit.

TESTS
  load_and_assert_gpus   - perform modprobe amdgpu, ensures that all 8 gpus are visible by amd-smi
  pci_link_check         - Ensure that the PCI speed and widths of all the gpus are as expected and not degraded
  get_UCEs               - Parse amd-smi to get the amount of uncorrectable errors that are detected on each of the gpus
  get_cpers              - Use the amd-smi ras tool to query the amount of cper files that have been generated since the most recent boot
  get_bad_pages          - Parse amd-smi tool to get the amound of bad memory pages that have been marked by the system
  ping                   - Perform a gpu to gpu RDMA write operation between every pair of gpus on the cluster. Fixes the write operations to the nearest NICs, ensures all NICs are functional.
  d2h                    - Run TransferBench cpu to gpu memory write using DMA engine executors, returns the bandwidth and validates that this speed is expected
  h2d                    - Run TransferBench gpu to cpu memory write using DMA engine executors, returns the bandwidth and validates that this speed is expected
  bidi                   - Run TransferBench bidirectional gpu <-> cpu memory write using DMA engine executors, returns the bandwidth and validates that this speed is expected
  allreduce              - Run rccl-test all-reduce across all the nodes of the cluster
  coralgemm              - Performs large-scale matrix multiplications efficiently on AMD GPUs using ROCm for deep learning and scientific computing.
  babelstream            - Benchmark tool that measures memory bandwidth performance on CPUs and GPUs by running simple streaming kernels (like copy, scale, add, triad) across different programming models.
  rochpl                 - Benchmarks HPC systems by solving dense linear systems on AMD GPUs using ROCm to measure peak floating-point performance.

BEHAVIOR
  • No arguments → all tests are run in a recommended order.
  • Unknown tests cause a friendly error with a list of valid options.

EXAMPLES
  # Run all tests on the cluster:
  ./check_boot_health.sh

  # Run a subset:
  ./check_boot_health.sh --tests get_UCEs,ping
  ./check_boot_health.sh -t "rochpl bidi allreduce"

  # Typical Slurm interactive setup prior to running:
  srun --pty -p compute -N 1 -n 1 -c 4 --mem=8G bash
  ./check_boot_health.sh --tests ping

NOTES
  • This script assumes Slurm is available. When inside an allocation (SLURM_JOB_ID is set),
    tests will typically use srun internally to fan out to nodes.
  • Output is dumped into the file: output.log
  • Errors are dumped into the file: error.log


EOF

  # Dynamic section listing the available tests from ALL_TESTS:
  echo "AVAILABLE TEST NAMES:"
  for t in "${ALL_TESTS[@]}"; do
    echo "  - $t"
  done
}



echo "SLURM_JOB_ID: $SLURM_JOB_ID"  
echo "SLURM_JOB_NODELIST: $SLURM_JOB_NODELIST"  
echo "SLURM_NNODES: $SLURM_NNODES"  
echo "SLURM_TASKS_PER_NODE: $SLURM_TASKS_PER_NODE"  
echo "SLURM_CPUS_PER_TASK: $SLURM_CPUS_PER_TASK"  
echo "SLURM_JOB_CPUS_PER_NODE: $SLURM_JOB_CPUS_PER_NODE"  
echo "SLURM_MEM_PER_NODE: $SLURM_MEM_PER_NODE"

NUM_NODES=$SLURM_NNODES


#Check if python3 is available
if ! command -v python3 &> /dev/null; then
    echo "Python3 not found. Attempting to install..."
    # Try installing Python3 using apt (Debian/Ubuntu-based systems)
    if command -v apt-get &> /dev/null; then
        sudo apt-get update
        sudo apt-get install -y python3 python3-venv python3-pip
    else
        echo "apt-get not available. Please install Python3 manually or use a module system."
        exit 1
    fi
fi


VENV_DIR="$HOME/training_stability_predictor"
python3 -m venv "$VENV_DIR"
source "$VENV_DIR/bin/activate"

pip install --upgrade pip
pip install jq

# Function to check sudo access
has_sudo_access() {
  sudo -n true 2>/dev/null
  return $?
}

# Check if user is root
if [ "$EUID" -eq 0 ]; then
  echo "User is root. Proceeding..." >&1
elif has_sudo_access; then
  echo "User has sudo privileges. Proceeding..." >&1
else
  echo "Error: You must be root or have sudo privileges to run this script." >&2
  exit 1
fi

echo "Beginning to load drivers and perform cluster health check..." >&1
# Load the driver and assert that all 8 of the gpus were listed on each of the allocated nodes
srun --nodes=$NUM_NODES --ntasks=$NUM_NODES --ntasks-per-node=1 ./load_and_assert_gpus.sh
if [ $? -ne 0 ]; then
    echo "ERROR: Failed to load and enumerate the gpus on one or more nodes. Refer to stderror for more information." >&1
    echo "ERROR: Exiting check_boot_health.sh - Could not load all gpus properly" >&2
    exit 1;
else
    echo "all gpus were loaded properly... Will now begin checking for uncorrectable/correctable OAM Errors" >&1
fi

echo "Finding the GPU, HIP ID, BDF, and NIC pairings..." >&1
srun --nodes=$NUM_NODES --ntasks=$NUM_NODES --ntasks-per-node=1 python3 find_pairings.py

echo "Running pci_link_check.sh to ensure all gpus have correct PCIe enumerations..."
srun --nodes=$NUM_NODES --ntasks=$NUM_NODES --ntasks-per-node=1 ./pci_link_check.sh
if [ $? -ne 0 ]; then
    echo "ERROR: PCIe enumeration or link speed failure on one or more nodes. Refer to stderror for more information." >&1
    echo "ERROR: Exiting check_boot_health.sh - PCIe enumeration or link speed failure" >&2
    exit 1;
else
    echo "all PCIe links and link speeds are set correctly. Continuing to amd-smi health checks..." >&1
fi

echo "Checking for Uncorrectable Errors..." >&1
srun --nodes=$NUM_NODES --ntasks=$NUM_NODES --ntasks-per-node=1 ./get_UCEs.sh
if [ $? -ne 0 ]; then
    echo "ERROR: Uncorrectable Errors were found on one or more nodes. Refer to stderror for more information." >&1
    echo "ERROR: Exiting get_UCEs.sh - one or more UNCORRECTABLE errors have been reported on the gpus, refer to stderr for which OAMs are having problems." >&2
    exit 1;
else
    echo "no UCEs found..." >&1
fi

echo "Checking for CPERs..." >&1
srun --nodes=$NUM_NODES --ntasks=$NUM_NODES --ntasks-per-node=1 ./get_cpers.sh

echo "Checking for bad pages..." >&1
srun --nodes=$NUM_NODES --ntasks=$NUM_NODES --ntasks-per-node=1 ./get_bad_pages.sh
if [ $? -ne 0 ]; then
    echo "ERROR: Bad pages found on one or more nodes. Refer to stderror for more information." >&1
    echo "ERROR: Exiting get_bad_pages.sh - bad pages have been reported on the gpus, refer to logs for which OAMs are having problems." >&2
    exit 1;
fi

echo "Beginning gpu to gpu benic ping test..."
#This part runs the gpu-gpu ping test (using ib_write_bw) to send data from each gpu to each other gpu
nodes=($(scontrol show hostname $SLURM_JOB_NODELIST))
for node in "${nodes[@]}"; do echo $node; done

for server in "${nodes[@]}"; do
  #load gpu-nic pairing for the host device
  declare -A gpu_to_nic_map
  while IFS=':' read -r key value; do
    key=$(echo "$key" | xargs)
    value=$(echo "$value" | xargs)
    gpu_to_nic_map["$key"]="$value"
  done < $HOME/cluster_health_check/$server/gpu_to_nic_mapping.txt


  for server_gpu in "${server_gpus[@]}"; do
    for client in "${nodes[@]}"; do
      if [[ "$server" -ne  "$client" ]]; then
        #load gpu-nic pairing for the client device

        for client_gpu in "${client_gpus[@]}"; do
          srun --nodes=1 --nodelist=$server bash -c "
            numactl -m \${server_numa[\$server_gpu]} -N \${server_numa[\$server_gpu]} ib_write_bw -d \${server_nics[\$server_gpu]} -x 1 -b -q 4 --report_gbits --use_rocm=\${server_gpu} -F -a 1 --tclass 96 &
          " &
          sleep 0.2
          srun --nodes=1 --nodelist=$client bash -c "
            numactl -m \${client_numa[\$client_gpu]} -N \${client_numa[\$client_gpu]} ib_write_bw -d \${client_nics[\$client_gpu]} -x 1 -q 4 --report_gbits --use_rocm=\${client_gpu} -F -a 1 --tclass 96 \$server_ips[\$client_gpu] 2>&1 | tee  -a /$HOME/cluster_health_check/server_${server}_gpu_${server_gpu}_pings.log &
          " &   
        done
      fi
    done
  done
done

# add code to download TransferBench here.

echo "Running device to host TransferBench BW test..."
srun --nodes=1 --ntasks=1 --ntasks-per-node=1 --export=NUM_WARMUPS=3,NUM_ITERATIONS=10,USE_HSA_DMA=1 python3 run_tb.py dma_d2h.cfg 1G
if [ $? -ne 0 ]; then
    echo "ERROR while running TransferBench d2h dma BW test" >&1
    echo "ERROR: Exiting d2h test" >&2
    exit 1;
else
    echo "Passed d2h dma bandwidth test" >&1
fi

echo "Running host to device TransferBench BW test..."
srun --nodes=1 --ntasks=1 --ntasks-per-node=1 --export=NUM_WARMUPS=3,NUM_ITERATIONS=10,USE_HSA_DMA=1 python3 run_tb.py dma_h2d.cfg 1G
if [ $? -ne 0 ]; then
    echo "ERROR while running TransferBench h2d dma BW test" >&1
    echo "ERROR: Exiting h2d test" >&2
    exit 1;
else
    echo "Passed h2d dma bandwidth test" >&1
fi

echo "Running host to device bidirectional TransferBench BW test..."
srun --nodes=1 --ntasks=1 --ntasks-per-node=1 --export=NUM_WARMUPS=3,NUM_ITERATIONS=10,USE_HSA_DMA=1 python3 run_tb.py dma_bidi.cfg 1G
if [ $? -ne 0 ]; then
    echo "ERROR while running TransferBench bidi dma BW test" >&1
    echo "ERROR: Exiting bidi test" >&2
    exit 1;
else
    echo "Passed bidi dma bandwidth test" >&1
fi

echo "Building OpenMPI and Rccl-Tests..."
./build_ompi.sh
if [ $? -ne 0 ]; then
    echo "ERROR: Couldn't build OpenMPI and RCCL-Tests" >&2
    exit 1;
else
    echo "Built OpenMPI and RCCL-Tests successfully" >&1
fi

echo "Running AllReduce with mpirun..."
srun --nodes=1 --ntasks=1 --ntasks-per-node=1 bash -c "mpirun -np 8 rccl-tests/build/all_reduce_perf -g 1"
if [ $? -ne 0 ]; then
    echo "ERROR: Failed to run AllReduce" >&2
    exit 1;
else
    echo "SUCCESS running AllReduce" >&1
fi

if [ ! -d CoralGemm ]; then
  export CMAKE_MODULE_PATH=/opt/rocm/share/rocm/cmake:${CMAKE_MODULE_PATH}
  export CMAKE_PREFIX_PATH=/opt/rocm/share/rocm/cmake:${CMAKE_PREFIX_PATH}
  git clone git@github.com:AMD-HPC/CoralGemm.git
  cd CoralGemm
  mkdir build
  cd build
  cmake ..
  make -j
  echo "Sucessfully built CoralGemm"
fi

echo "Running DGEMM/SGEMM tests..."
srun --nodes=1 --ntasks=1 --ntasks-per-node=1 bash -c "./gemm R_64F R_64F R_64F R_64F OP_N OP_T"
if [ $? -ne 0 ]; then
    echo "ERROR: Failed to run SGEMM" >&2
    exit 1;
else
    echo "SUCCESS running SGEMM" >&1
fi
srun --nodes=1 --ntasks=1 --ntasks-per-node=1 bash -c "./gemm R_32F R_32F R_32F R_32F OP_N OP_T"
if [ $? -ne 0 ]; then
    echo "ERROR: Failed to run DGEMM" >&2
    exit 1;
else
    echo "SUCCESS running DGEMM" >&1
fi

#This is assuming the system being run on is a MI350/355X
if [ ! -d BabelStream ]; then
  git clone ssh://gerrit-git.amd.com:29418/ast/ec/shoreline/BabelStream
  cd BabelStream
  srun --nodes=1 --ntasks=1 --ntasks-per-node=1 bash -c "hipcc -O3 -DDWORDS_PER_LANE=4 -DNONTEMPORAL=1 -DCHUNKS_PER_BLOCK=1 -DTBSIZE=512 -std=c++17 --offload-arch=$(rocm_agent_enumerator | sed -n '$p') -DHIP main.cpp HIPStream.cpp -lhiprand -o hip-stream"
else
  echo "BabelStream directory already exists"
fi
#assuming the user is running SPX-NPS1
# Set number of loops to run to increase runtime
ITERATIONS=2000
NUM_DEVICES=$(rocm_agent_enumerator | grep -o 'gfx' | wc -l) && echo $NUM_DEVICES
for (( i=0; i<${NUM_DEVICES}; i++ )); do ROCR_VISIBLE_DEVICES=$i ./hip-stream -e -s $((256 * 1024 * 1024)) -n ${ITERATIONS} 2>&1 | tee babelstream_device_${i}_$(date "+%Y-%m-%d-%H-%M-%S").log & done ; wait




SELECTED_TESTS=()   # array populated from CLI, defaults to ALL_TESTS if empty

parse_args() {
  if [[ $# -eq 0 ]]; then
    return 0
  fi

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help)
        print_help
        exit 0
        ;;
      -t|--tests)
        if [[ $# -lt 2 ]]; then
          echo "error: $1 requires an argument (comma- or space-separated list of tests)" >&2
          echo "try: $0 --help" >&2
          exit 2
        fi
        # Split tests and append to SELECTED_TESTS
        local raw="$2"
        shift 2
        mapfile -t _tmp < <(split_list_to_array "$raw")
        SELECTED_TESTS+=("${_tmp[@]}")
        ;;
      --) # end of options
        shift
        break
        ;;
      -*)
        echo "error: unknown option: $1" >&2
        echo "try: $0 --help" >&2
        exit 2
        ;;
      *)
        echo "error: unexpected positional argument: $1" >&2
        echo "try: $0 --help" >&2
        exit 2
        ;;
    esac
  done
}


validate_tests() {
  local bad=()
  local t
  for t in "${SELECTED_TESTS[@]}"; do
    if ! contains "$t" "${ALL_TESTS[@]}"; then
      bad+=("$t")
    fi
  done

  if (( ${#bad[@]} > 0 )); then
    echo "error: unknown test name(s): ${bad[*]}" >&2
    echo -n "valid tests: " >&2
    (IFS=,; echo "${ALL_TESTS[*]}") >&2
    exit 2
  fi
}


run_tests() {
  local tests=("$@")
  # If no specific tests requested, run them all
  if (( ${#tests[@]} == 0 )); then
    tests=("${ALL_TESTS[@]}")
  fi

  echo "Selected tests: ${tests[*]}"
  echo "Slurm job: ${SLURM_JOB_ID:-<none>}  Nodes: ${SLURM_JOB_NUM_NODES:-<unknown>}"
  echo

  local name func
  for name in "${tests[@]}"; do
    func="test_${name}"
    if declare -F "$func" >/dev/null 2>&1; then
      echo "=== [$name] ==============================================="
      "$func"
      echo
    else
      echo "warn: test function not implemented: $func" >&2
    fi
  done
}


main() {
  parse_args "$@"
  # Deduplicate while preserving order (optional)
  if (( ${#SELECTED_TESTS[@]} > 0 )); then
    declare -A seen=()
    local t deduped=()
    for t in "${SELECTED_TESTS[@]}"; do
      # normalize to lowercase
      t="${t,,}"
      if [[ -z "${seen[$t]:-}" ]]; then
        deduped+=("$t")
        seen["$t"]=1
      fi
    done
    SELECTED_TESTS=("${deduped[@]}")
    validate_tests
  fi

  run_tests "${SELECTED_TESTS[@]}"
}


