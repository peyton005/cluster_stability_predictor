
#!/usr/bin/env bash
set -Eeuo pipefail

# -----------------------------
# Config: define your available tests here
# -----------------------------
# Add/remove tests to this list as you implement them.
# The convention here is each test name maps to a bash function named "test_<name>"
# e.g., "gpu" -> function test_gpu() { ... }
ALL_TESTS=(ping gpu ib disk cpu mem)

# -----------------------------
# Help / Usage
# -----------------------------
print_help() {
  local script
  script="$(basename "$0")"
  cat <<'EOF'
check_boot_health.sh — Run cluster health checks and quick performance probes via Slurm.

USAGE
  check_boot_health.sh [OPTIONS]

DESCRIPTION
  Runs a suite of health and performance tests across the Slurm cluster.
  If called with no options, ALL available tests are executed.

OPTIONS
  -t, --tests <LIST>   Comma- or space-separated list of tests to run.
                       Examples: --tests ping,gpu   |   -t "cpu mem disk"

  -h, --help           Show this help and exit.

TESTS
  ping   - Verify node reachability & basic latency (e.g., via srun/hostname or ping)
  gpu    - Check GPU visibility/health (e.g., nvidia-smi or rocm-smi)
  ib     - InfiniBand/NVLink quick link sanity (e.g., ibv_devinfo, nvidia-smi nvlink)
  disk   - Disk I/O sanity (e.g., fio or dd speed on local scratch)
  cpu    - CPU sanity / burn check (e.g., stress-ng, OpenMP microbenchmark)
  mem    - Memory bandwidth sanity (e.g., stream or numactl bandwidth tests)

BEHAVIOR
  • No arguments → all tests are run in a recommended order.
  • Unknown tests cause a friendly error with a list of valid options.

EXAMPLES
  # Run all tests on the cluster:
  ./check_boot_health.sh

  # Run a subset:
  ./check_boot_health.sh --tests gpu,ib
  ./check_boot_health.sh -t "cpu mem disk"

  # Typical Slurm interactive setup prior to running:
  srun --pty -p compute -N 1 -n 1 -c 4 --mem=8G bash
  ./check_boot_health.sh --tests ping

NOTES
  • This script assumes Slurm is available. When inside an allocation (SLURM_JOB_ID is set),
    tests will typically use srun internally to fan out to nodes.
  • Wire your site-specific commands inside the test_* functions below.

EOF

  # Dynamic section listing the available tests from ALL_TESTS:
  echo "AVAILABLE TEST NAMES:"
  for t in "${ALL_TESTS[@]}"; do
    echo "  - $t"
  done
}

# -----------------------------
# Utilities
# -----------------------------
contains() {
  # usage: contains "needle" "${haystack[@]}"
  local needle="$1"; shift || true
  local x
  for x in "$@"; do
    [[ "$x" == "$needle" ]] && return 0
  done
  return 1
}

split_list_to_array() {
  # Converts a comma/space separated string into an array (echo as lines, caller reads)
  # usage: mapfile -t arr < <(split_list_to_array "$STR")
  local raw="${1:-}"
  # Normalize commas to spaces, squeeze repeated whitespace
  raw="${raw//,/ }"
  # shellcheck disable=SC2001
  echo "$raw" | sed -E 's/[[:space:]]+/\n/g' | sed '/^$/d'
}

# Optional helper: run a local bash function across nodes via srun by shipping its definition.
# - Requires an active allocation (e.g., via salloc/sbatch) or srun will do an on-demand allocation.
run_function_across_nodes() {
  local func_name="$1"; shift || true
  local tasks="${1:-}"
  # If caller didn’t specify tasks, default to 1 task per node if inside allocation.
  if [[ -z "$tasks" ]]; then
    if [[ -n "${SLURM_JOB_NUM_NODES:-}" ]]; then
      tasks="$SLURM_JOB_NUM_NODES"
    else
      tasks=1
    fi
  fi

  # Export the function body and execute on remote shells
  # Note: typeset -f prints the function definition; quote carefully.
  local func_def
  func_def="$(typeset -f "$func_name")"

  srun --ntasks="$tasks" --ntasks-per-node=1 bash -lc "$func_def; $func_name"
}

# -----------------------------
# Test implementations (stub examples)
# Replace the bodies with your real site-specific checks
# -----------------------------
test_ping() {
  echo "[ping] Checking node reachability via hostname..."
  # Example fan-out: list node hostnames
  srun -l hostname
}

test_gpu() {
  echo "[gpu] Checking GPU visibility..."
  # NVIDIA:
  if command -v nvidia-smi >/dev/null 2>&1; then
    srun -l bash -lc 'nvidia-smi --query-gpu=name,memory.total,temperature.gpu --format=csv,noheader'
  # AMD:
  elif command -v rocm-smi >/dev/null 2>&1; then
    srun -l bash -lc 'rocm-smi -g'
  else
    echo "[gpu] No GPU tool (nvidia-smi or rocm-smi) found on PATH."
  fi
}

test_ib() {
  echo "[ib] Checking InfiniBand / NVLink basics..."
  # IB device info (if present)
  if command -v ibv_devinfo >/dev/null 2>&1; then
    srun -l ibv_devinfo | sed 's/^/  /'
  else
    echo "[ib] ibv_devinfo not found."
  fi
  # NVLink summary (NVIDIA)
  if command -v nvidia-smi >/dev/null 2>&1; then
    srun -l bash -lc 'nvidia-smi nvlink --status || true'
  fi
}

test_disk() {
  echo "[disk] Quick disk sanity using dd (non-destructive tmp file)..."
  srun -l bash -lc 'tmpfile=$(mktemp -p ${TMPDIR:-/tmp} ddtest.XXXX); \
    dd if=/dev/zero of="$tmpfile" bs=1M count=256 oflag=direct status=none && \
    sync && \
    dd if="$tmpfile" of=/dev/null bs=1M iflag=direct status=none && \
    rm -f "$tmpfile" && echo "  OK"'
}

test_cpu() {
  echo "[cpu] Quick CPU burn/verification..."
  # Light burn using sha256sum repeatedly (portable)
  srun -l bash -lc 'head -c 100M </dev/zero | sha256sum >/dev/null && echo "  OK"'
}

test_mem() {
  echo "[mem] Memory bandwidth proxy (simple memset/read loop in python)..."
  srun -l python - <<'PY'
import os, time, mmap
size_mb = int(os.environ.get("MB", "512"))
buf = bytearray(size_mb*1024*1024)
t0 = time.time()
for i in range(0, len(buf), 4096):
    buf[i] = 1
dt = time.time() - t0
bw = size_mb/dt
print(f"  Touched {size_mb} MB in {dt:.2f}s (~{bw:.1f} MB/s)")
PY
}

# -----------------------------
# Argument parsing & dispatch
# -----------------------------
SELECTED_TESTS=()   # array populated from CLI, defaults to ALL_TESTS if empty

parse_args() {
  if [[ $# -eq 0 ]]; then
    return 0
  fi

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help)
        print_help
        exit 0
        ;;
      -t|--tests)
        if [[ $# -lt 2 ]]; then
          echo "error: $1 requires an argument (comma- or space-separated list of tests)" >&2
          echo "try: $0 --help" >&2
          exit 2
        fi
        # Split tests and append to SELECTED_TESTS
        local raw="$2"
        shift 2
        mapfile -t _tmp < <(split_list_to_array "$raw")
        SELECTED_TESTS+=("${_tmp[@]}")
        ;;
      --) # end of options
        shift
        break
        ;;
      -*)
        echo "error: unknown option: $1" >&2
        echo "try: $0 --help" >&2
        exit 2
        ;;
      *)
        echo "error: unexpected positional argument: $1" >&2
        echo "try: $0 --help" >&2
        exit 2
        ;;
    esac
  done
}

validate_tests() {
  local bad=()
  local t
  for t in "${SELECTED_TESTS[@]}"; do
    if ! contains "$t" "${ALL_TESTS[@]}"; then
      bad+=("$t")
    fi
  done

  if (( ${#bad[@]} > 0 )); then
    echo "error: unknown test name(s): ${bad[*]}" >&2
    echo -n "valid tests: " >&2
    (IFS=,; echo "${ALL_TESTS[*]}") >&2
    exit 2
  fi
}

run_tests() {
  local tests=("$@")
  # If no specific tests requested, run them all
  if (( ${#tests[@]} == 0 )); then
    tests=("${ALL_TESTS[@]}")
  fi

  echo "Selected tests: ${tests[*]}"
  echo "Slurm job: ${SLURM_JOB_ID:-<none>}  Nodes: ${SLURM_JOB_NUM_NODES:-<unknown>}"
  echo

  local name func
  for name in "${tests[@]}"; do
    func="test_${name}"
    if declare -F "$func" >/dev/null 2>&1; then
      echo "=== [$name] ==============================================="
      "$func"
      echo
    else
      echo "warn: test function not implemented: $func" >&2
    fi
  done
}

main() {
  parse_args "$@"
  # Deduplicate while preserving order (optional)
  if (( ${#SELECTED_TESTS[@]} > 0 )); then
    declare -A seen=()
    local t deduped=()
    for t in "${SELECTED_TESTS[@]}"; do
      # normalize to lowercase
      t="${t,,}"
      if [[ -z "${seen[$t]:-}" ]]; then
        deduped+=("$t")
        seen["$t"]=1
      fi
    done
    SELECTED_TESTS=("${deduped[@]}")
    validate_tests
  fi

  run_tests "${SELECTED_TESTS[@]}"
}

