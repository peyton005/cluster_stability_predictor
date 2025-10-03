#!/bin/bash

declare -A oam_bdf
#Load the stored {"OAM#": "HIP_BDF"}
oam_mapping="/$HOME/cluster_health_check/$(hostname)/oam_mapping.txt"
while IFS= read -r line; do
    if [[ "$line" =~ ^[0-7]:\ ([0-9]),\ ([0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-9]+)$ ]]; then
        oam="${BASH_REMATCH[1]}"
        bdf="${BASH_REMATCH[2]}"
        oam_bdf["$oam"]="$bdf"
    fi
done < "$oam_mapping"

expected_speed="32GT/s"
expected_width="x16"
#Go through lspci and ensure that each gpu has linkspeed 36GT/s and linkwidth x16
for oam in "${!oam_bdf[@]}"; do
    bdf="${oam_bdf[$oam]}"
    echo "$bdf"
    pci_output=$(sudo lspci -vv -s "$bdf") 
    cur_line=$(echo "$pci_output" | grep 'LnkSta:')
    
    speed=$(echo "$cur_line" | sed -n 's/.*Speed \([^ ]*\).*/\1/p')
    width=$(echo "$cur_line" | sed -n 's/.*Width \([^ ]*\).*/\1/p')
    echo "Speed: $speed"
    echo "Width: $width"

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
    echo "One or more devices on $NODE_NAME failed the link speed check."
    exit 1
fi

echo "GPUs passed the link check"