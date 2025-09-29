#!/bin/bash

$NODE_NAME = $(hostname | cut . -f1)

sudo amd-smi ras --cper --severity nonfatal-uncorrected fatal --folder ~/cpers_and_bad_pages/cpers/$(hostname)/uces.json --json
sudo amd-smi ras --cper --severity nonfatal-corrected --folder ~/cpers_and_bad_pages/cpers/$(hostname)/ces.json --json

total_retired=0
total_pending=0
total_unres=0

output=$(sudo amd-smi bad-pages)

# Initialize total counters
total_retired=0
total_pending=0
total_unres=0

json="{}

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
            echo "GPU $gpu_id has bad pages:"
            echo "  RETIRED: $retired"
            echo "  PENDING: $pending"
            echo "  UN_RES: $unres"
        fi

        # Add to totals
        total_retired=$((total_retired + retired))
        total_pending=$((total_pending + pending))
        total_unres=$((total_unres + unres))
    fi
done <<< "$output"

# Print total summary
total_all=$((total_retired + total_pending + total_unres))
echo "Total bad pages across all GPUs:"
echo "  RETIRED: $total_retired"
echo "  PENDING: $total_pending"
echo "  UN_RES: $total_unres"
echo "  TOTAL: $total_all"
