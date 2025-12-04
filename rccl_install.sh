#!/bin/bash

####################################
#
# Script to pull and build rccl + mpi
# Run tests within rccl container for better isolation
#
# After done testing, turn numa balancing back on
# sudo bash -c "echo 1 > /proc/sys/kernel/numa_balancing"
###################################
set -e
build_dir=$1
mkdir $build_dir
cd $build_dir
WORKDIR=$PWD
 
## building mpich
cd ${WORKDIR}
if [ ! -d mpich ]
then
wget https://www.mpich.org/static/downloads/4.1.2/mpich-4.1.2.tar.gz
mkdir -p mpich
tar -zxf mpich-4.1.2.tar.gz -C mpich --strip-components=1
cd mpich
mkdir build
cd build
../configure --prefix=${WORKDIR}/mpich/install
make -j 16
make install
fi
rm mpich-4.1.2.tar.gz
 
## building rccl (develop)
cd ${WORKDIR}
if [ ! -d rccl ]
then
git clone https://github.com/ROCm/rccl -b develop
cd rccl
mkdir build
cd build
CXX=/opt/rocm/bin/hipcc cmake -DCMAKE_PREFIX_PATH=/opt/rocm/ -DCMAKE_INSTALL_PREFIX=${WORKDIR}/rccl/build/release ..
make -j 16
make install
fi
 
## building rccl-tests (develop)
cd ${WORKDIR}
if [ ! -d rccl-tests ]
then
git clone https://github.com/ROCmSoftwarePlatform/rccl-tests
cd rccl-tests
mkdir build
cd build
CXX=/opt/rocm/bin/hipcc cmake -DCMAKE_PREFIX_PATH="${WORKDIR}/rccl/build/release;/opt/rocm/" -DMPI_PATH=${WORKDIR}/mpich/install ..
make -j 16
fi