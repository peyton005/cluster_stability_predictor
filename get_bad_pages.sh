#!/bin/bash

output=$(sudo amd-smi bad-pages)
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
            echo "WARNING: GPU $gpu_id has bad pages: RETIRED: $retired PENDING: $pending UN_RES: $unres" >&2
        fi

        # Add to totals
        total_retired=$((total_retired + retired))
        total_pending=$((total_pending + pending))
        total_unres=$((total_unres + unres))
    fi
done <<< "$output"

# Print total summary
total_all=$((total_retired + total_pending + total_unres))
if [ $total_all -gt -]; then
    echo "WARNING: host $(hostname) bad pages across all GPUs: $total_all" >&2
else
    echo "Host $(hostname) has 0 bad pages"
fi