#!/bin/bash

$NODE_NAME = $(hostname | cut . -f1)

sudo amd-smi ras --cper