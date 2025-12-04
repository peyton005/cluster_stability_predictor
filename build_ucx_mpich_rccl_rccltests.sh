#!/bin/bash -x
WORKDIR=$PWD
ROCM_PATH=/opt/rocm

## building ucx
echo "Building ucx on $(hostname)"
cd ${WORKDIR}
if [ ! -d ucx ]
then
    wget https://github.com/openucx/ucx/releases/download/v1.16.0/ucx-1.16.0.tar.gz
    mkdir -p ucx
    tar -zxf ucx-1.16.0.tar.gz -C ucx --strip-components=1
    cd ucx
    mkdir build
    cd build
    ../configure --prefix=${WORKDIR}/ucx/install --with-rocm=${ROCM_PATH}
    make -j 16
    make install
fi
## building ompi
echo "Building mpich on $(hostname)"
cd ${WORKDIR}
if [ ! -d mpich ]
then
    wget https://www.mpich.org/static/downloads/4.1.2/mpich-4.1.2.tar.gz
    mkdir -p mpich
    tar -zxf mpich-4.1.2.tar.gz -C mpich --strip-components=1
    cd mpich
    mkdir build
    cd build
    ../configure --prefix=${WORKDIR}/mpich/install --with-ucx=embedded --disable-fortran
    make -j 16
    make install
fi
MPI_INSTALL_DIR=${WORKDIR}/mpich/install

## building rccl (develop)
echo "Building rccl on $(hostname)"
cd ${WORKDIR}
if [ ! -d rccl ]
then
    git clone https://github.com/ROCm/rccl -b develop
    cd rccl
    ./install.sh -l
fi
RCCL_INSTALL_DIR=${WORKDIR}/rccl/build/release

export PATH=${MPI_INSTALL_DIR}/bin:${ROCM_PATH}/bin:$PATH
export LD_LIBRARY_PATH=${RCCL_INSTALL_DIR}/lib:${MPI_INSTALL_DIR}/lib:$LD_LIBRARY_PATH


## building rccl-tests (develop)
echo "Building rccl-tests on $(hostname)"
cd ${WORKDIR}
if [ ! -d rccl-tests ]
then
    git clone https://github.com/ROCm/rccl-tests
    cd rccl-tests
    make MPI=1 MPI_HOME=${MPI_INSTALL_DIR} NCCL_HOME=${RCCL_INSTALL_DIR} -j
fi

