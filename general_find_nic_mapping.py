import subprocess


def parse_lstopo_output(output):
    BACKWARD = 7
    FORWARD = 4

    lines = output.splitlines()
    gpu_nic_map = {}

    for i, line in enumerate(lines):

        content = line.strip()
        if '(ProcessingAccelerator)' in content:
            gpu_id = content.split()[1] if len(content.split()) > 1 else content

            for index in range(i-BACKWARD, i+FORWARD):
                
                if "OpenFabrics" in lines[index] and index < i:
                    nic_content = lines[index].strip()
                    nic_name = nic_content.split('"')[1] if '"' in nic_content else nic_content
                    gpu_nic_map[gpu_id] = nic_name
                    break
                
                if "(Ethernet)" in lines[index] and index > i:
                    nic_content = lines[index].strip()
                    nic_name = nic_content.split()[1] if nic_content else "empty string found"
                    gpu_nic_map[gpu_id] = nic_name
                    break
        
    return gpu_nic_map


if __name__ == "__main__":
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