#!/bin/bash

echo "Removing uxc, ompi, mpich, rccl, and rccl-tests on node $(hostname)"
rm -rf ucx
rm -rf ompi
rm -rf mpich
rm -rf rccl
rm -rf rccl-tests