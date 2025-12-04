import os
from node import Node
from gpu_nic_pairing import GPU, NIC
import find_pairings
import socket
import json
from pathlib import Path

def read_file(path):
    try:
        if not os.path.exists(path):
            print(f"File not found: {path}")
            return ["", 1] #Return code 1 for file not found
        
        with open(path, 'r') as f:
            content = f.readlines()
            print(f"Read from {path}: {content}")
            return content, 0 # Return code 0 for success
        
    except Exception as e:
        print(f"Error reading {path}: {e}")
        return ["", 2] # Return code 2 for read error
    
hostname = socket.gethostname()
home_dir = os.environ.get("HOME")
json_path = os.path.join(home_dir, "training_stability_predictor", hostname, "gpu_to_nic_mapping.json")
with open(json_path, "r") as f:
    node_data = json.load(f)
    host_node = Node.from_dict(node_data)


for gpu, nic in host_node.oam_nic_pairings.items():
    print(f"GPU HIP ID: {gpu.hip_id}, OAM ID: {gpu.oam_id}, BDF: {gpu.bdf}")
    print(f"NIC Name: {nic.netdev}, Link: {nic.linkname}, BDF: {nic.bdf}, IP: {nic.ip}")
    print("-" * 40)

gpu_link_stat = dict()
for gpu in host_node.oam_nic_pairings.keys():
    gpu_link_stat[gpu.hip_id] = dict()
    gpu_pci_root_path = f"/sys/bus/pci/devices/{gpu.bdf}"
    pci_path = Path(gpu_pci_root_path)
    pci_tree_data = dict()
    print(f"checking GPU-{gpu.hip_id} PCIe tree: {pci_path}")

    for sub_path in [pci_path] + list(pci_path.parents):
        dir_name = sub_path.name
        link_speed_log = sub_path / "current_link_speed"
        link_width_log = sub_path / "current_link_width"

        if dir_name.startswith("pci"):
            print(f"Reached root bridge: {sub_path}, stopping.")
            break

        print(f"Checking: {sub_path}")
        speed, rc = read_file(link_speed_log)
        speed = speed[0].strip()

        width, rc = read_file(link_width_log)
        width = width[0].strip()

        print(f"{gpu.hip_id} -> {dir_name}: Link Speed: {speed}, Link Width: {width}")
        pci_tree_data[dir_name] = {
            'link_speed': speed.split()[0],
            'link_width': width
        }

    gpu_link_stat[gpu.hip_id] = pci_tree_data

print(gpu_link_stat)

