#!/usr/bin/env bash
# Prints the path of a java @argfile with the JVM options the demos need. TornadoVM comes from Maven
# Central as dependencies of the demos (root pom.xml): no TornadoVM SDK and no TORNADOVM_HOME.
#
#   --enable-native-access=ALL-UNNAMED   TornadoVM reaches the GPU driver through the FFM API
#   --add-modules jdk.incubator.vector   jitllm's CPU code uses the Vector API
#   -Dtornado.<backend>.priority=N       which backend runs: the CUDA, OpenCL and Metal drivers are
#                                        all on the class path, and TornadoVM ranks OpenCL first
#                                        by default (Apple's OpenCL, on a Mac)
#
# The backend ranked first: JITLLM_BACKEND=cuda|opencl|metal; else Metal on macOS, CUDA where NVIDIA's
# driver and the CUDA toolkit's NVRTC (which compiles the CUDA kernels) are installed, otherwise OpenCL.
# Then the others, CUDA, OpenCL, Metal. The backend ranked first must work on the machine: TornadoVM does
# not fall back from it (CUDA first without NVIDIA's driver fails at the first kernel launch).
set -euo pipefail

# Whether the dynamic linker knows the library: ldconfig is in /sbin, not on every user's PATH.
has_library() {
    local ldconfig listing
    ldconfig=$(command -v ldconfig 2>/dev/null || true)
    [[ -n "$ldconfig" ]] || for ldconfig in /sbin/ldconfig /usr/sbin/ldconfig; do [[ -x "$ldconfig" ]] && break; done
    [[ -x "$ldconfig" ]] || return 1
    listing=$("$ldconfig" -p 2>/dev/null) || true   # whole listing first: grep -q under pipefail
    [[ "$listing" == *"$1"* ]]                        # can kill ldconfig with SIGPIPE
}

has_nvrtc() {
    has_library libnvrtc.so && return 0
    local f
    for f in /usr/local/cuda*/lib64/libnvrtc.so* /usr/local/cuda*/targets/*/lib/libnvrtc.so*; do
        [[ -e "$f" ]] && return 0
    done
    return 1
}

backend="${JITLLM_BACKEND:-}"
if [[ -z "$backend" ]]; then
    if [[ "$(uname -s)" == Darwin ]]; then
        backend=metal
    elif { has_library libcuda.so || [[ -e /usr/lib/wsl/lib/libcuda.so.1 ]]; } && has_nvrtc; then
        backend=cuda
    else
        backend=opencl
    fi
fi
case "$backend" in
    cuda|opencl|metal) ;;
    *) echo "JITLLM_BACKEND must be cuda, opencl or metal, not '$backend'" >&2; exit 2 ;;
esac

order="$backend"
for b in cuda opencl metal; do
    [[ "$b" == "$backend" ]] || order="$order $b"
done

argfile="${TMPDIR:-/tmp}/jitllm-demo-jvm-$backend.args"
{
    echo "--enable-native-access=ALL-UNNAMED"
    echo "--add-modules jdk.incubator.vector"
    n=3
    for b in $order; do
        echo "-Dtornado.$b.priority=$n"
        n=$((n - 1))
    done
} > "$argfile"
printf '%s\n' "$argfile"
