#!/bin/bash
# Automate rocHPL build using InfinityHub
# Detect ROCm and MPI paths, default ROCm to /opt/rocm

set -e
MPI_INSTALL_DIR=./mpich/install
export PATH=${MPI_INSTALL_DIR}/bin:${ROCM_PATH}/bin:$PATH
export LD_LIBRARY_PATH=${RCCL_INSTALL_DIR}/lib:${MPI_INSTALL_DIR}/lib:$LD_LIBRARY_PATH

# --- Detect ROCm ---
ROCM_PATH=${ROCM_PATH:-"/opt/rocm"}
if [ ! -d "$ROCM_PATH" ]; then
    echo "ERROR: ROCm not found at $ROCM_PATH. Please set ROCM_PATH."
    exit 1
fi
echo "Detected ROCm at: $ROCM_PATH"


# --- Detect MPI ---
# Try common MPI locations or use module environment
if command -v mpirun &>/dev/null; then
    MPI_PATH=$(dirname "$(dirname "$(command -v mpirun)")")
elif [ -n "$MPI_HOME" ]; then
    MPI_PATH="$MPI_HOME"
else
    echo "ERROR: MPI not found. Please load MPI module or set MPI_HOME."
fi
echo "Detected MPI at: $MPI_PATH"


# --- Clone rocHPL ---
REPO_URL="https://github.com/ROCmSoftwarePlatform/rocHPL.git"
BRANCH="main"

if [ ! -d "rocHPL" ]; then
    echo "Cloning rocHPL repository..."
    git clone -b $BRANCH $REPO_URL
else
    echo "rocHPL directory already exists. Skipping clone."
fi

cd rocHPL

# --- Build rocHPL ---
echo "Building rocHPL with ROCm=$ROCM_PATH and MPI=$MPI_PATH"
./install.sh --with-rocm="$ROCM_PATH" --with-mpi="../mpich"

echo "rocHPL installation completed successfully!"

sudo bash -c "echo 0 > /proc/sys/kernel/numa_balancing"