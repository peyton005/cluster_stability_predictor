import os
import subprocess
from pathlib import Path
import sys
from node import Node
from gpu_nic_pairing import GPU, NIC
import find_pairings
import socket
import json

hostname = socket.gethostname()
home_dir = os.environ.get("HOME")
json_path = os.path.join(home_dir, "training_stability_predictor", hostname, "gpu_to_nic_mapping.json")
with open(json_path, "r") as f:
    node_data = json.load(f)
    host_node = Node.from_dict(node_data)

