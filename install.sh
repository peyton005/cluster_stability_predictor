#!/bin/bash
set -e

INSTALL_DIR="$HOME/installation_dir"
UCX_VERSION="1.16.0"
MPICH_VERSION="4.1.2"
RCCL_REPO="https://github.com/ROCmSoftwarePlatform/rccl.git"
ROCM_PATH="/opt/rocm"

mkdir -p $INSTALL_DIR
export PATH="$INSTALL_DIR/bin:$PATH"
export LD_LIBRARY_PATH="$INSTALL_DIR/lib:$LD_LIBRARY_PATH"

echo "=== RCCL Installation Script ==="
echo "Install directory: $INSTALL_DIR"


# -------------------------------
# 0. Check CMake
# -------------------------------
if ! command -v cmake &>/dev/null; then
    echo "[INFO] CMake not found. Installing latest version..."
    cd $INSTALL_DIR
    wget https://cmake.org/files/v3.27/cmake-3.27.7.tar.gz
    tar -zxvf cmake-3.27.7.tar.gz
    cd cmake-3.27.7    
    # Check for OpenSSL
    if ldconfig -p | grep -q libssl; then
        echo "[INFO] OpenSSL found. Building CMake with OpenSSL support..."
        ./bootstrap --prefix=$INSTALL_DIR
    else
        echo "[WARN] OpenSSL not found. Building CMake without OpenSSL..."
        ./bootstrap --prefix=$INSTALL_DIR -- -DCMAKE_USE_OPENSSL=OFF
    fi

    make -j 16
    make install
    export PATH="$INSTALL_DIR/bin:$PATH"
else
    echo "[INFO] CMake found: $(cmake --version)"
fi

# -------------------------------
# 0.5. Check ROCm and hipcc
# -------------------------------
if [ ! -x "$ROCM_PATH/bin/hipcc" ]; then
    echo "[ERROR] hipcc not found at $ROCM_PATH/bin/hipcc"
    echo "Please install ROCm or verify ROCM_PATH."
    exit 1
else
    echo "[INFO] ROCm found at $ROCM_PATH"
fi


# -------------------------------
# 1. Check UCX
# -------------------------------
if ! ldconfig -p | grep -q libucp; then
    echo "[INFO] UCX not found. Installing UCX $UCX_VERSION..."
    cd $INSTALL_DIR
    wget https://github.com/openucx/ucx/releases/download/v$UCX_VERSION/ucx-$UCX_VERSION.tar.gz
    mkdir -p ucx
    tar -zxf ucx-$UCX_VERSION.tar.gz -C ucx --strip-components=1
    cd ucx
    mkdir build
    cd build
    ../configure --prefix=$INSTALL_DIR/ucx/install --with-rocm=${ROCM_PATH}
    make -j 16
    make install
else
    echo "[INFO] UCX already installed."
fi

# -------------------------------
# 2. Check MPI
# -------------------------------
if ! command -v mpicc &>/dev/null; then
    echo "[INFO] MPI not found. Installing OpenMPI..."
    cd $INSTALL_DIR
    wget https://www.mpich.org/static/downloads/$MPICH_VERSION/mpich-$MPICH_VERSION.tar.gz
    mkdir -p mpich
    tar -zxf mpich-$MPICH_VERSION.tar.gz -C mpich --strip-components=1
    cd mpich
    mkdir build
    cd build
    ../configure --prefix=$INSTALL_DIR/mpich/install --with-ucx=$INSTALL_DIR/ucx/install --disable-fortran
    make -j 16
    make install
else
    echo "[INFO] MPI already installed."
fi

# -------------------------------
# 3. Check RCCL
# -------------------------------
if [ ! -d "$INSTALL_DIR/rccl" ]; then
    echo "[INFO] RCCL not found. Cloning and building RCCL..."
    cd $INSTALL_DIR
    git clone $RCCL_REPO -b develop
    cd rccl
    mkdir -p build && cd build
    CXX=$ROCM_PATH/bin/hipcc cmake -DCMAKE_PREFIX_PATH=$ROCM_PATH -DCMAKE_INSTALL_PREFIX=$INSTALL_DIR/rccl/install ..
    make -j 16
    make install
else
    echo "[INFO] RCCL already installed."
fi

if [ ! -d "$INSTALL_DIR/rccl-tests" ]; then
    echo "[INFO] rccl-tests not found. Cloning and building rccl-tests..."
    cd $INSTALL_DIR
    git clone https://github.com/ROCmSoftwarePlatform/rccl-tests
    cd rccl-tests
    mkdir build && cd build
    CXX=$ROCM_PATH/bin/hipcc cmake -DCMAKE_PREFIX_PATH="$INSTALL_DIR/rccl/install;$ROCM_PATH" -DMPI_PATH=$INSTALL_DIR/mpich/install ..
    make -j 16
fi

# -------------------------------
# 4. Environment Setup
# -------------------------------
echo "[INFO] Writing environment setup script..."
cat <<EOF > $INSTALL_DIR/env.sh
export PATH="$INSTALL_DIR/bin:\$PATH"
export LD_LIBRARY_PATH="$INSTALL_DIR/lib:\$LD_LIBRARY_PATH"
export OMPI_MCA_opal_cuda_support=true
export OMPI_MCA_btl=self,vader,rocm
export OMPI_MCA_pml=ucx
export UCX_TLS=rocm,cuda_copy,gdr_copy,sm,self
EOF

echo "[INFO] Installation complete!"
echo "Run: source $INSTALL_DIR/env.sh"
