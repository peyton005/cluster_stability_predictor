
import subprocess

def parse_lstopo_output(output):
    lines = output.splitlines()
    gpu_nic_map = {}
    stack = []

    for i, line in enumerate(lines):
        #indent = len(line) - len(line.lstrip())
        content = line.strip()

        # Check if current line is a NIC
        if content.startswith('OpenFabrics'):
            nic_name = content.split('"')[1] if '"' in content else content
            # find the closest GPU
            for j in range(i + 1, min(i + 21, len(lines))):
              next_line = lines[j].strip()
              if '(ProcessingAccelerator)' in next_line:
            # Find the PCI ID from the line before the GPU line
                  pci_line = lines[j].strip()
                  if pci_line.startswith('PCI'):
                    gpu_id = pci_line.split()[1] if len(pci_line.split()) > 1 else pci_line
                    gpu_nic_map[gpu_id] = nic_name
                  break

    return gpu_nic_map

# Run lstopo and capture its output
try:
    result = subprocess.run(['lstopo'], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=True)
    lstopo_output = result.stdout
    gpu_nic_mapping = parse_lstopo_output(lstopo_output)
    print("GPU to NIC Mapping:")
    print(gpu_nic_mapping)
except subprocess.CalledProcessError as e:
    print("Error running lstopo:", e.stderr)
except FileNotFoundError:
    print("The 'lstopo' command is not found. Please install hwloc.")
