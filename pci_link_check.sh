#!/bin/bash

declare -A oam_bdf
#Load the stored {"OAM#": "HIP_BDF"}
oam_mapping="/$HOME/cluster_health_check/$(hostname)/gpu_to_nic_mapping.txt"
while IFS= read -r line; do
    oam=$(echo "$line" | awk -F'_' '{print $2}')
    bdf=$(echo "$line" | awk -F'_' '{print $3}' | awk -F':' '{print $1":"$2":"$3}')
    oam_bdf["$oam"]="$bdf"
done < "$oam_mapping"

expected_speed="32GT/s"
expected_width="x16"
all_ok=true
#Go through lspci and ensure that each gpu has linkspeed 36GT/s and linkwidth x16
for oam in "${!oam_bdf[@]}"; do
    bdf="${oam_bdf[$oam]}"
    pci_output=$(sudo lspci -vv -s "$bdf") 
    cur_line=$(echo "$pci_output" | grep 'LnkSta:')
    
    speed=$(echo "$cur_line" | sed -n 's/.*Speed \([^ ]*\).*/\1/p')
    width=$(echo "$cur_line" | sed -n 's/.*Width \([^ ]*\).*/\1/p')

    if [[ "$speed" != "$expected_speed" ]]; then
        echo "OAM $oam (BDF: $bdf) on node: $(hostname) has link speed $speed (expected: $expected_speed)" >&2
        all_ok=false
    fi

    if [[ "$width" != "$expected_width" ]]; then
        echo "OAM $oam (BDF: $bdf) on node: $(hostname) has link speed $speed (expected: $expected_speed)" >&2
        all_ok=false
    fi
done

if ! $all_ok; then
    echo "One or more devices on $NODE_NAME failed the link speed check." >&2
    exit 1
fi

echo "GPUs passed the link check" >&1