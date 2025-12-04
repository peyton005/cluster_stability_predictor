import subprocess
import re
import statistics
import os
import sys

def run_transferbench(config_path, size_arg):
    # Define paths
    binary = f"{os.environ['HOME']}/TransferBench/TransferBench"

    # Run the command
    try:
        result = subprocess.run(
            ["stdbuf", "-oL", binary, config_path, size_arg],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            check=True
        )
    except subprocess.CalledProcessError as e:
        print("TransferBench failed to run.")
        print("Error:", e.stderr)
        return

    output = result.stdout

    # Parse bandwidths from Aggregate (CPU) lines
    bandwidths = []
    for line in output.splitlines():
        match = re.search(r"Aggregate \\(CPU\\).*?([\\d.]+) GB/s", line)
        if match:
            bandwidths.append(float(match.group(1)))

    if not len(bandwidths) != 8:
        print("Expected 8 bandwidth results, but found:", len(bandwidths))
        return

    # Compute average and outliers
    avg_bw = statistics.mean(bandwidths)
    outliers = []
    for i in range(len(bandwidths)):
        others = bandwidths[:i] + bandwidths[i+1:]
        avg_others = statistics.mean(others)
        if abs(bandwidths[i] - avg_others) > 0.1 * avg_others:
            outliers.append((i + 1, bandwidths[i]))


    # determine max theoretical bandwidth
    max_bw = 32 * (128/130) / 8 * 16 # 32 GT/s * 128 bit encoding per 130 bits / 8 bits per byte * 16 lanes for PCIe gen5 x16
    threshold = 0.9 * max_bw
    below_threshold = [(i + 1, bw) for i, bw in enumerate(bandwidths) if bw < threshold]

    for test_num, bw in below_threshold:
        print(f"  Test {test_num}: {bw:.3f} GB/s WARNING LOW BANDWIDTH")
        sys.exit(1)        
    # Print results
    print(f"Average Bandwidth: {avg_bw:.3f} GB/s")
    print("Outliers (±10% deviation):", outliers)

if __name__ == "__main__":
    if len(sys.argv) != 3:
        print("Usage: python run_transferbench.py <config_file> <size>")
        sys.exit(1)
    config_file = sys.argv[1]
    size = sys.argv[2]
    run_transferbench(config_file, size)
