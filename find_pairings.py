from node import Node
from gpu_nic_pairing import GPU, NIC
import subprocess
import re
import os
import json
import socket

def run_cmd(cmd):
    return subprocess.run(cmd, shell=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True).stdout.strip()

def extract_bus(bdf):
    bus_hex = bdf.split(':')[1]
    return int(bus_hex, 16)


#hostname = os.environ.get("SLURMD_NODENAME")   CHANGE FOR SLURM
hostname = socket.gethostname()
amd_smi_output = run_cmd("sudo -n amd-smi")
lines = amd_smi_output.splitlines()

host = Node(hostname)

# Parse AMD SMI for GPU info
gpu_list = []
for i, line in enumerate(lines):
    bdf_match = re.match(r'^\|\s+([0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-9])', line)
    if bdf_match:
        bdf = bdf_match.group(1)
        if i + 1 < len(lines):
            next_line = lines[i + 1]
            hip_oam_match = re.match(r'^\|\s+([0-7])\s+([0-7])\s+([0-7])\s+', next_line)
            if hip_oam_match:
                hip_id = hip_oam_match.group(2)
                oam_id = hip_oam_match.group(3)
                gpu = GPU(hip_id, oam_id, bdf)
                gpu_list.append(gpu)


# Get NIC list from RDMA
nic_list = []
rdma_output = run_cmd("rdma link show")
for line in rdma_output.splitlines():
    netdev = line.strip().split()[-1]
    linkname = line.split()[1].split('/')[0]
    #print("netdev: ", netdev, " linkname: ", linkname)
    bdf = run_cmd(f"ethtool -i {netdev} | grep -i bus | awk '{{print $NF}}'")
    nicip = run_cmd(f"ip a | grep -i \"{netdev}\" | grep -i \"inet\" | head -n 1 | awk \'{{print $2}}\' | cut -d\'/\' -f1")
    nic = NIC(netdev, linkname, bdf, nicip)
    nic_list.append(nic)

#find the closest gpu to each nic using bdf value comparision
for gpu in gpu_list:
    gpu_bus = extract_bus(gpu.bdf)
    closest_nic = ""
    smallest_diff = float(120000)

    for nic in nic_list:
        nic_bdf = nic.bdf
        nic_bus = extract_bus(nic_bdf)
        diff = abs(gpu_bus - nic_bus)
        if diff < smallest_diff:
            smallest_diff = diff
            closest_nic = nic
    
    host.add_gpu_nic_pairing(gpu, closest_nic)

#Save the mappings to json NFS file
home_dir = os.environ.get("HOME")
output_dir = os.path.join(home_dir, "cluster_health_check", hostname)
os.makedirs(output_dir, exist_ok=True)

output_file = os.path.join(output_dir, "gpu_to_nic_mapping.json")
with open(output_file, "w") as f:
    json.dump(host.to_dict(), f, indent=2)

# print("Saved the following gpu to nic mappings on node: ", hostname)
# for gpu, nic in host.oam_nic_pairings.items():
#     print(f"GPU: {gpu}")
#     print(f"NIC: {nic}")
#     print("-" * 40)
