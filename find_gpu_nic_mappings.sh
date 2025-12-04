#!/bin/bash

AMD_SMI_OUTPUT=$(sudo -n amd-smi)
declare -A oam_map
#oam_map will store the HIP-ID_OAM-ID_BDF: 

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
            hip_id="${BASH_REMATCH[2]}"
            oam_id="${BASH_REMATCH[3]}"
            oam_map["${hip_id}_${oam_id}_${bdf}"]=""
        fi
    fi
done


# parse rdma to get NIC Name, BDF, and IP address
nic_list=()

#get the NIC RDMA visible name ex: "benic4p1"
while read -r line; do
    netdev=$(echo "$line" | awk '{print $NF}')
    nic_list+=("$netdev")
done < <(rdma link show)


# Get the BDF for each NIC device
for i in "${!nic_list[@]}"; do
    nic="${nic_list[$i]}"
    bdf=$(ethtool -i "$nic" | grep -i "bus" | awk '{print $NF}') 
    nic_list[$i]="${nic_list[$i]}_$bdf"  
done

# get the IP addresses
for i in "${!nic_list[@]}"; do
    nic="${nic_list[$i]%%_*}"
    adr=$(ip a | grep -i "$nic" | grep -i "inet" | head -n 1 | awk '{print $2}' | cut -d'/' -f1)
    nic_list[$i]="${nic_list[$i]}_$adr"
done

extract_bus() {
    local bus_hex=$(echo "$1" | cut -d':' -f2)
    printf "%d\n" "0x$bus_hex"
}

for gpu_bdf in "${!oam_map[@]}"; do
    gpu_bus=$(extract_bus "$gpu_bdf")
    closest_nic=""
    smallest_diff=9999

    for nic_bdf in "${nic_list[@]}"; do
        nic_bus=$(extract_bus "$nic_bdf")
        diff=$((gpu_bus > nic_bus ? gpu_bus - nic_bus : nic_bus - gpu_bus))

        if (( diff < smallest_diff )); then     
            smallest_diff=$diff
            closest_nic=$nic_bdf
        fi
    done

    oam_map[$gpu_bdf]=$closest_nic
done

# save the mapping to NFS
if [ ! -d "$HOME/cluster_health_check/$(hostname)" ]; then
    mkdir -p "$HOME/cluster_health_check/$(hostname)"
fi
> "$HOME/cluster_health_check/$(hostname)/gpu_to_nic_mapping.txt"
for item in "${!oam_map[@]}"; do
    echo "${item}: ${oam_map[$item]}" >> "$HOME/cluster_health_check/$(hostname)/gpu_to_nic_mapping.txt"
done