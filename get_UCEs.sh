#!/bin/bash

#THIS FILE WILL RETURN THE FOLLOWING DECLARATIVE ARRAY: {"hip_id": "oam_id"_"bdf"}

#this part will use amd-smi metric to get the number of uncorrectable errors for each gpu
total_uncorrectable=0

#$NODE_NAME = $(hostname | cut . -f1)

AMD_SMI_OUTPUT=$(sudo -n amd-smi)
declare -A oam_map

while IFS= read -r line; do
    lines+=("$line")
done <<< "$AMD_SMI_OUTPUT"

# parse amd-smi to extract BDF and HIP ID and OAM id
for ((i=0; i<${#lines[@]}; i++)); do
    line="${lines[$i]}"
    if [[ "$line" =~ ^\|[[:space:]]+([0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-9]) ]]; then
        bdf="${BASH_REMATCH[1]}"
        next_line="${lines[$((i+1))]}"
        if [[ "$next_line" =~ ^\|[[:space:]]+([0-7])[[:space:]]+([0-7])[[:space:]]+([0-7])[[:space:]] ]]; then
            hip_id="${BASH_REMATCH[1]}"
            oam_id="${BASH_REMATCH[3]}"
            oam_map["${hip_id}"]="${oam_id}_${bdf}"
        fi
    fi
done

oam_mapping_file="$HOME/cluster_health_check/$(hostname)/oam_mapping.txt"

mkdir -p "$HOME/cluster_health_check/$(hostname)"
# Create the file if it doesn't exist
if [ ! -f "$oam_mapping_file" ]; then
    touch "$oam_mapping_file"
    echo "HIP_ID: OAM_ID, BDF" >> "$oam_mapping_file"
    for hip_id in "${!oam_map[@]}"; do
        value="${oam_map[$hip_id]}"
        oam="${value%%_*}"
        bdf="${value#*_}"
        echo "$hip_id: $oam, $bdf" >> "$oam_mapping_file"
    done
fi

# oam map save to file
for hip_id in "${!oam_map[@]}"; do
    value="${oam_map[$hip_id]}"
    oam="${value%%_*}"
    bdf="${value#*_}"
    echo "$hip_id: $oam, $bdf" >> "$oam_mapping_file"
done


# Print the associative array

# for key in "${!oam_map[@]}"; do
#     value="${oam_map[$key]}"
#     oam="${value%%_*}"
#     bdf="${value#*_}"
#     echo "HIP $key -> OAM $oam, BDF $bdf"
# done


for i in {0..7}; do
    UCE_COUNT=$(sudo -n amd-smi metric -g $i | grep "TOTAL_UNCORRECTABLE_COUNT" | awk '{print $2}')
    if [[ "$UCE_COUNT" =~ ^[0-9]+$ ]] && [ "$UCE_COUNT" -ne 0 ]; then
        total_uncorrectable=$((total_uncorrectable + UCE_COUNT))
        value="${oam_map[$i]}"
        oam="${value%%_*}"
        echo "There were $UCE_COUNT uncorrectable errors found on OAM $i(BDF "${value#*_}") on node $NODE_NAME" >&2
    fi
done
if [ "$total_uncorrectable" -gt 0 ]; then
    echo "A total of $total_uncorrectable uncorrectable errors were found on the node $NODE_NAME" >&2
    #echo "Please check stderr file, there were uncorrectable errors found on one or more of the nodes" >&1
    exit 1
fi
