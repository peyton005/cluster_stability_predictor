#!/bin/bash

#NOT USING THIS



sudo amd-smi ras --cper --severity nonfatal-uncorrected fatal --folder $HOME/cluster_health_check/$(hostname)/cpers_and_bad_pages/cpers/uncorrectable.json --json
sudo amd-smi ras --cper --severity nonfatal-corrected --folder $HOME/cluster_health_check/$(hostname)/cpers_and_bad_pages/cpers/correctable.json --json




# This part of the script collects the amount of bad-pages for the node and stores it in the file: ~/cpers_and_bad_pages/bad_pages/$(hostname)
output=$(sudo amd-smi bad-pages)
outfile=$HOME/cpers_and_bad_pages/bad_pages/$(hostname)

# Initialize total counters
total_retired=0
total_pending=0
total_unres=0

json="{}"

# Loop through each GPU block
while read -r line; do
    if [[ $line =~ GPU:\ ([0-9]+) ]]; then
        gpu_id=${BASH_REMATCH[1]}
        retired=0
        pending=0
        unres=0
    elif [[ $line =~ RETIRED:\ ([0-9]+)\ bad\ pages\ found\. ]]; then
        retired=${BASH_REMATCH[1]}
    elif [[ $line =~ PENDING:\ ([0-9]+)\ bad\ pages\ found\. ]]; then
        pending=${BASH_REMATCH[1]}
    elif [[ $line =~ UN_RES:\ ([0-9]+)\ bad\ pages\ found\. ]]; then
        unres=${BASH_REMATCH[1]}

        # After UN_RES, we have all 3 values for this GPU
        if (( retired > 0 || pending > 0 || unres > 0 )); then
            echo "GPU $gpu_id has bad pages: RETIRED: $retired" PENDING: $pending" UN_RES: $unres" >> $outfile
        fi

        # Add to totals
        total_retired=$((total_retired + retired))
        total_pending=$((total_pending + pending))
        total_unres=$((total_unres + unres))
    fi
done <<< "$output"

# Print total summary
total_all=$((total_retired + total_pending + total_unres))
echo "Total bad pages across all GPUs: $total_all" >> $outfile

# make sure all gpu pcie speeds are good
declare -A pci_addr=(
    ["OAM0"]="0000:c6:00.0"
    ["OAM1"]="0000:e5:00.0"
    ["OAM2"]="0000:a6:00.0"
    ["OAM3"]="0000:85:00.0"
    ["OAM4"]="0000:46:00.0"
    ["OAM5"]="0000:65:00.0"
    ["OAM6"]="0000:26:00.0"
    ["OAM7"]="0000:05:00.0"
)
expected_speed="32GT/s"
all_ok=true

for addr in "${pci_addr[@]}"; do
    pci_output=$(sudo lspci -vvv -s "$addr") # add check for sudo
    speed=$(echo "$output" | grep -oP 'LnkSta: Speed \K[^\s]+')
    if [[ "$speed" != "$expected_speed" ]]; then
        echo "${pci_addr[addr]} on node: $NODE_NAME has link speed '$speed' (expected: $expected_speed)" >> $error_log
        all_ok=false
    fi
done
if ! $all_ok; then
    echo "One or more devices on $NODE_NAME failed the link speed check."
    exit 1
fi

nodename_file=$HOME/cluster_health_check/nodes
$(hostname) > $nodename_file