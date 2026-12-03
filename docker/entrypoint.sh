#!/usr/bin/env bash
#
# Entrypoint for the ComfyUI Intel Arc Pro B50 image.
# Based on https://github.com/heroeswearkapes/comfyui-intel-xpu (MIT).

set -e

COMFYUI_DIR="${COMFYUI_DIR:-/opt/ComfyUI}"
COMFYUI_PORT="${COMFYUI_PORT:-8188}"
ENABLE_MANAGER="${ENABLE_MANAGER:-true}"

echo "=================================================="
echo " ComfyUI Intel Arc Pro B50"
echo " Source commit: ${COMFYUI_GIT_SHA:-unknown}"
echo "=================================================="
echo

# ---------------------------------------------------------------------------
# Environment information
# ---------------------------------------------------------------------------

echo "[INFO] Python:"
python --version

echo
echo "[INFO] PyTorch:"
python - <<'PY'
import torch

print(f"PyTorch version: {torch.__version__}")
print(f"XPU support compiled: {hasattr(torch, 'xpu')}")

if hasattr(torch, "xpu"):
    try:
        available = torch.xpu.is_available()
        print(f"XPU available: {available}")

        if available:
            count = torch.xpu.device_count()
            print(f"XPU device count: {count}")

            for i in range(count):
                print(f"XPU {i}: {torch.xpu.get_device_name(i)}")
        else:
            print("[WARNING] No Intel XPU device is currently available.")

    except Exception as exc:
        print(f"[WARNING] Unable to initialize Intel XPU: {exc}")
PY

echo

# ---------------------------------------------------------------------------
# Check for Intel DRM devices
# ---------------------------------------------------------------------------

if [ -d /dev/dri ]; then
    echo "[INFO] /dev/dri devices:"
    ls -la /dev/dri
else
    echo "[WARNING] /dev/dri does not exist."
    echo "[WARNING] Intel GPU devices may not have been passed to the container."
fi

echo

# ---------------------------------------------------------------------------
# Initialize persistent ComfyUI directories
# ---------------------------------------------------------------------------

echo "[INFO] Initializing persistent directories..."

mkdir -p /config/user /input /output /custom_nodes /models

# Model subfolders recorded from this ComfyUI version at build time.
if [ -f /opt/comfyui-model-dirs.txt ]; then
    while IFS= read -r dir; do
        [ -n "${dir}" ] && mkdir -p "/models/${dir}"
    done < /opt/comfyui-model-dirs.txt
fi

echo "[INFO] Persistent directories ready."
echo

# ---------------------------------------------------------------------------
# Optional user-installed Python packages
# ---------------------------------------------------------------------------

python /opt/pip_packages.py

echo

# ---------------------------------------------------------------------------
# Optional ComfyUI CLI arguments
# ---------------------------------------------------------------------------

EXTRA_CLI_ARGS=()

if [[ -n "${CLI_ARGS:-}" ]]; then
    echo "[INFO] Additional ComfyUI CLI arguments:"
    echo "[INFO] ${CLI_ARGS}"

    mapfile -d '' -t EXTRA_CLI_ARGS < <(
        python - "${CLI_ARGS}" <<'PY'
import shlex
import sys

for argument in shlex.split(sys.argv[1]):
    sys.stdout.buffer.write(argument.encode() + b"\0")
PY
    )
else
    echo "[INFO] No additional ComfyUI CLI arguments requested."
fi

echo

# ---------------------------------------------------------------------------
# ComfyUI Manager (built into ComfyUI, installed from manager_requirements.txt)
# ---------------------------------------------------------------------------

MANAGER_ARGS=()

case "${ENABLE_MANAGER,,}" in
    1|true|yes|on)
        echo "[INFO] ComfyUI Manager enabled (--enable-manager)."
        MANAGER_ARGS=(--enable-manager)
        ;;
    *)
        echo "[INFO] ComfyUI Manager disabled (ENABLE_MANAGER=${ENABLE_MANAGER})."
        ;;
esac

echo

# ---------------------------------------------------------------------------
# Start ComfyUI
# ---------------------------------------------------------------------------

if [ ! -f "${COMFYUI_DIR}/main.py" ]; then
    echo "[ERROR] ComfyUI main.py not found in ${COMFYUI_DIR}"
    exit 1
fi

echo "=================================================="
echo " Starting ComfyUI"
echo " Port: ${COMFYUI_PORT}"
echo "=================================================="
echo

cd "${COMFYUI_DIR}"

# --user-directory keeps saved workflows, settings and the ComfyUI database
# in /config so they survive container recreation.
exec python main.py \
    --listen 0.0.0.0 \
    --port "${COMFYUI_PORT}" \
    --user-directory /config/user \
    "${MANAGER_ARGS[@]}" \
    "${EXTRA_CLI_ARGS[@]}" \
    "$@"
