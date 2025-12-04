#!/bin/bash

#This part runs the gpu-gpu ping test (using ib_write_bw) to send data from each gpu to each other gpu
node=$(hostname)
server=$node
client=$node


#load gpu-nic pairing for the host device
declare -A server_gpu_to_nic_map
while IFS=' ' read -r key value; do
  key=$(echo "$key" | xargs)
  gpu="${key%%_*}"
  value=$(echo "$value" | xargs)
  nic="${value%%_*}"
  server_ip="${value##*_}"
  server_gpu_to_nic_map["$gpu"]="${nic}_${server_ip}"
done < $HOME/cluster_health_check/$node/gpu_to_nic_mapping.txt

#load ordered gpu list -> server_gpus

  #load ordered nic list -> server_nics
  #load ordered NUMA list -> server_numa
  #load ordered nic ips -> server_ips
    for server_gpu in "${!server_gpu_to_nic_map[@]}"; do
      server_nic_ip="${server_gpu_to_nic_map["$server_gpu"]}"
      server_nic="${server_nic_ip%%_*}"
      server_ip="${server_nic_ip##*_}"
      for client in $node; do

        if [[ "$server" -ne  "$client" ]]; then
          #load gpu-nic pairing for the client device

          declare -A client_gpu_to_nic_map
          while IFS=' ' read -r new_key new_value; do
            new_key=$(echo "$new_key" | xargs)
            client_gpu="${new_key%%_*}"
            new_value=$(echo "$new_value" | xargs)
            client_nic="${new_value%%_*}"
            client_gpu_to_nic_map["$client_gpu"]="${client_nic}"
          done < $HOME/cluster_health_check/$node/gpu_to_nic_mapping.txt

          #load ordered gpu list
          #load ordered nic list
          #load ordered NUMA list
          for client_gpu in "${!client_gpu_to_nic_map[@]}"; do
            client_nic="${client_gpu_to_nic_map[$client_gpu]}"
            server_numa=0
            client_numa=0
            if (( server_gpu >= 4 )); then
              server_numa=1
            fi
            if (( client_gpu >= 4 )); then
              client_numa=1
            fi


            srun --nodes=1 --nodelist=$server bash -c "
              numactl -m \${server_numa} -N \${server_numa} ib_write_bw -d \${server_nic} -x 1 -b -q 4 --report_gbits --use_rocm=\${server_gpu} -F -a 1 --tclass 96 &
            " &
            sleep 0.2
            srun --nodes=1 --nodelist=$client bash -c "
              numactl -m \${client_numa} -N \${client_numa} ib_write_bw -d \${client_nic} -x 1 -q 4 --report_gbits --use_rocm=\${client_gpu} -F -a 1 --tclass 96 \${server_ip} 2>&1 | tee  -a /$HOME/cluster_health_check/server_${server}_gpu_${server_gpu}_pings.log &
            " &   
          done
        fi
      done
    done
  done