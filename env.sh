#!/bin/bash

export PATH=/opt/ompi/bin:$PATH
export LD_LIBRARY_PATH=/opt/ompi/lib:/opt/ucx/lib:/opt/rccl/lib:$LD_LIBRARY_PATH

# MPI and UCX settings for ROCm
export OMPI_MCA_opal_cuda_support=true
export OMPI_MCA_btl=self,vader,rocm
export OMPI_MCA_pml=ucx
export UCX_TLS=rocm,cuda_copy,gdr_copy,sm,self
