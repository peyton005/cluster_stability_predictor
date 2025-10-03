#!/bin/bash
#SBATCH --job-name=check_boot_health
#SBATCH --ntasks=8
#SBATCH --ntasks-per-node=1
#SBATCH --gpus-per-node=8
#SBATCH --gpus-per-task=8
#SBATCH --nodes=8


# Function to check sudo access
has_sudo_access() {
  sudo -n true 2>/dev/null
  return $?
}

# Check if user is root
if [ "$EUID" -eq 0 ]; then
  echo "User is root. Proceeding..."
elif has_sudo_access; then
  echo "User has sudo privileges. Proceeding..."
else
  echo "Error: You must be root or have sudo privileges to run this script." >&2
  exit 1
fi


echo "Beginning to load drivers and perform cluster health check..."
# Load the driver and assert that all 8 of the gpus were listed on each of the allocated nodes
srun --nodes=8 --ntasks=8 --ntasks-per-node=1 ./load_and_assert_gpus.sh
if [ $? -ne 0 ]; then
    echo "ERROR: Failed to load and enumerate the gpus on one or more nodes. Refer to stderror for more information." >&1
    echo "ERROR: Exiting check_boot_health.sh - Could not load all gpus properly" >&2
    exit 1;
else
    echo "all gpus were loaded properly... Will now begin checking for uncorrectable/correctable OAM Errors" >&1
fi

srun --nodes=8 --ntasks --ntasks-per-node=1 ./get_UCEs.sh
if [ $? -ne 0 ]; then
    echo "ERROR: Uncorrectable Errors were found on one or more nodes. Refer to stderror for more information." >&1
    echo "ERROR: Exiting get_UCEs.sh - one or more UNCORRECTABLE errors have been reported on the gpus, refer to stderr for which OAMs are having problems." >&2
    exit 1;
else
    echo "no UCEs found..." >&1



