#!/bin/bash

declare -A hip_oam_bdf
#Load the stored {"OAM#": "HIP_BDF"}
oam_mapping="/$HOME/cluster_health_check/$(hostname)/gpu_to_nic_mapping.txt"

json_file="/$HOME/cluster_health_check/$(hostname)/gpu_to_nic_mapping.json"

# Read and parse JSON using jq
if ! command -v jq &> /dev/null; then
    echo "jq is required but not installed. Please install jq."
    exit 1
fi

# Populate the associative array
while IFS= read -r hip; do
    oam=$(jq -r ".[] | select(.hip_id == \"$hip\") | .oam_id" "$json_file")
    bdf=$(jq -r ".[] | select(.hip_id == \"$hip\") | .bdf" "$json_file")
    hip_oam_bdf["$hip"]="${oam}_${bdf}"
done < <(jq -r '.[].hip_id' "$json_file")

# Print the array contents
for hip in "${!hip_oam_bdf[@]}"; do
    echo "HIP-ID: $hip -> ${hip_oam_bdf[$hip]}"
done



while IFS= read -r line; do
    hip=$(echo "$line" | awk -F'_' '{print $1}')
    oam=$(echo "$line" | awk -F'_' '{print $2}')
    bdf=$(echo "$line" | awk -F'_' '{print $3}' | awk -F':' '{print $1":"$2":"$3}')
    hip_oam_bdf["$hip"]="${oam}_${bdf}"
done < "$oam_mapping"

#this part will use amd-smi metric to get the number of uncorrectable errors for each gpu
total_uncorrectable=0


for i in "${!hip_oam_bdf[@]}"; do
    UCE_COUNT=$(sudo -n amd-smi metric -g $i | grep "TOTAL_UNCORRECTABLE_COUNT" | awk '{print $2}')
    if [[ "$UCE_COUNT" =~ ^[0-9]+$ ]] && [ "$UCE_COUNT" -ne 0 ]; then
        total_uncorrectable=$((total_uncorrectable + UCE_COUNT))
        value="${oam_bdf[$i]}"
        oam="${hip_oam_bdf[$i]%%_*}"
        bdf=$(echo "${hip_oam_bdf[$i]}" | awk -F'_' '{print $NF}')
        echo "There were $UCE_COUNT uncorrectable errors found on OAM $i(BDF $bdf) on node $(hostname)" >&2
    fi
done
if [ "$total_uncorrectable" -gt 0 ]; then
    echo "A total of $total_uncorrectable uncorrectable errors were found on the node $(hostname)" >&2
    #echo "Please check stderr file, there were uncorrectable errors found on one or more of the nodes" >&1
    exit 1
else 
    echo "no UCEs found on the node $(hostname)" >&1
fi