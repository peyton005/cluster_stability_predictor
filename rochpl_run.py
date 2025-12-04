import os
import subprocess
import math

def run_cmd(cmd):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True).stdout.strip()

def get_nodes():
    return run_cmd("scontrol show hostnames $SLURM_NODELIST").splitlines()

def build_host_string(nodes, ranks_per_node):
    """Build host string for mpirun."""
    return ",".join([f"{node}:{ranks_per_node}" for node in nodes])

def compute_params(num_nodes, ranks_per_node, node_type="MI350"):
    """Compute P, Q, N, NB based on node type and count."""
    total_ranks = num_nodes * ranks_per_node
    # Make P and Q square-ish
    P = int(math.sqrt(total_ranks))
    Q = total_ranks // P
    # Set N based on node type
    NB = 640
    if node_type in ("MI300X", "MI308X"):
        N = 158080
    elif node_type in ("MI350X", "MI355X"):
        N = 193920
    elif node_type == "MI325X":
        N = 181120
    else: 
        N = 123264
        NB = 576
    return P, Q, N, NB

def detect_nics():
    """Detect all NICs from /sys/class/infiniband/."""
    nic_path = "/sys/class/infiniband/"
    if os.path.exists(nic_path):
        nics = sorted(os.listdir(nic_path))  # e.g., ['bnxt_re0', 'bnxt_re1', ...]
        return nics
    else:
        raise RuntimeError(f"NIC path {nic_path} not found!")


def run_rochpl(nodes, ranks_per_node, P, Q, N, NB):
    """Run rocHPL using mpirun with all NICs and RoCE enabled."""
    host_string = build_host_string(nodes, ranks_per_node)
    total_ranks = len(nodes) * ranks_per_node
    nics = detect_nics()
    nic_list = ",".join(nics)  # Join NICs for OpenMPI
    os.environ["UCX_NET_DEVICES"] = "all"
    cmd = (
        f"mpirun --report-bindings --display-map --allow-run-as-root "
        f"-host {host_string} -np {total_ranks} "
        f"--mca pml ucx "
        f"--mca btl_openib_if_include bnxt_re0, bnxt_re1, bnxt_re2, bnxt_re3, bnxt_re4, bnxt_re5, bnxt_re6, bnxt_re7 "
        f"--mca btl_openib_allow_ib 1 "
        f"--mca btl_openib_roce_enable 1 "
        f"./rocHPL/build/bin/rochpl -P {P} -Q {Q} -N {N} --NB {NB}"
    )
    print("Running command:", cmd)
    subprocess.run(cmd, shell=True)



if __name__ == "__main__":
    nodes = get_nodes()
    ranks_per_node = int(os.environ.get("RANKS_PER_NODE", 8))
    node_type = os.environ.get("NODE_TYPE", "MI350")
    P, Q, N, NB = compute_params(len(nodes), ranks_per_node, node_type)
    run_rochpl(nodes, ranks_per_node, P, Q, N, NB)