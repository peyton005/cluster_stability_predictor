#!/bin/bash

declare -A hip_oam_bdf
#Load the stored {"OAM#": "HIP_BDF"}
oam_mapping="/$HOME/cluster_health_check/$(hostname)/gpu_to_nic_mapping.txt"
while IFS= read -r line; do
    hip=$(echo "$line" | awk -F'_' '{print $1}')
    oam=$(echo "$line" | awk -F'_' '{print $2}')
    bdf=$(echo "$line" | awk -F'_' '{print $3}' | awk -F':' '{print $1":"$2":"$3}')
    hip_oam_bdf["$hip"]="$oam"
done < "$oam_mapping"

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
            echo "WARNING: GPU ${hip_oam_bdf["$hip"]} has bad pages: RETIRED: $retired PENDING: $pending UN_RES: $unres" >&2
        fi

        # Add to totals
        total_retired=$((total_retired + retired))
        total_pending=$((total_pending + pending))
        total_unres=$((total_unres + unres))
    fi
done <<< "$output"

# Print total summary
total_all=$((total_retired + total_pending + total_unres))
if [ "$total_all" -gt 0 ]; then
    echo "WARNING: host $(hostname) bad pages across all GPUs: $total_all" >&2
else
    echo "Host $(hostname) has 0 bad pages" >&1
fi