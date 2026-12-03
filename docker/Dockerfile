# syntax=docker/dockerfile:1
#
# ComfyUI for Intel Arc Pro B50 (Battlemage) using native PyTorch XPU.
#
# Based on https://github.com/heroeswearkapes/comfyui-intel-xpu (MIT; see
# docker/LICENSE). Unlike that image, this one does NOT clone upstream
# ComfyUI: it builds from THIS repository, so changes on the
# Intel-Arc-Pro-B50 branch end up in the image.
#
# Build from the repository root:
#   docker build -f docker/Dockerfile -t comfyui-intel-b50 .

ARG UBUNTU_VERSION=26.04
FROM ubuntu:${UBUNTU_VERSION}

LABEL org.opencontainers.image.title="ComfyUI Intel Arc Pro B50"
LABEL org.opencontainers.image.description="ComfyUI with native PyTorch XPU support for the Intel Arc Pro B50"
LABEL org.opencontainers.image.licenses="GPL-3.0"

ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    COMFYUI_DIR=/opt/ComfyUI \
    COMFYUI_PORT=8188

# ---------------------------------------------------------------------------
# Base dependencies, including Intel Level Zero and OpenCL GPU runtimes
# ---------------------------------------------------------------------------

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    git \
    python3 \
    python3-pip \
    python3-venv \
    libgl1 \
    libglib2.0-0 \
    libgomp1 \
    libze1 \
    libze-intel-gpu1 \
    intel-opencl-icd \
    intel-ocloc \
    libigc2 \
    aria2 \
    unzip \
    wget \
    && rm -rf /var/lib/apt/lists/*

# ---------------------------------------------------------------------------
# Python virtual environment
# ---------------------------------------------------------------------------

RUN python3 -m venv /opt/venv

ENV PATH="/opt/venv/bin:${PATH}"

RUN pip install --upgrade pip setuptools wheel \
    && pip install huggingface_hub

# ---------------------------------------------------------------------------
# PyTorch XPU (native Intel GPU support; IPEX is intentionally not used)
# ---------------------------------------------------------------------------

RUN pip install \
    torch \
    torchvision \
    torchaudio \
    --index-url https://download.pytorch.org/whl/xpu \
    && pip freeze | grep -iE '^(torch|torchvision|torchaudio)==' > /opt/torch-constraints.txt \
    && cat /opt/torch-constraints.txt

# ---------------------------------------------------------------------------
# ComfyUI Python dependencies
#
# Installed before the source is copied so code-only changes reuse this
# layer. The constraints file stops pip from swapping the XPU torch build
# for a CUDA one from PyPI.
# ---------------------------------------------------------------------------

COPY requirements.txt manager_requirements.txt /tmp/comfyui-reqs/

RUN pip install \
    -r /tmp/comfyui-reqs/requirements.txt \
    -r /tmp/comfyui-reqs/manager_requirements.txt \
    -c /opt/torch-constraints.txt \
    && rm -rf /tmp/comfyui-reqs

# ---------------------------------------------------------------------------
# ComfyUI source from this repository
# ---------------------------------------------------------------------------

COPY . ${COMFYUI_DIR}

WORKDIR ${COMFYUI_DIR}

# ---------------------------------------------------------------------------
# Persistent data directories
#
# External Docker/Unraid volumes mount here and ComfyUI's own directories
# are symlinked to them. The list of model subfolders is recorded from the
# source so the entrypoint creates every folder this ComfyUI version knows.
# ---------------------------------------------------------------------------

RUN find ${COMFYUI_DIR}/models -mindepth 1 -maxdepth 1 -type d -printf '%f\n' \
        | sort > /opt/comfyui-model-dirs.txt \
    && mkdir -p /config /models /input /output /custom_nodes \
    && rm -rf \
        ${COMFYUI_DIR}/models \
        ${COMFYUI_DIR}/input \
        ${COMFYUI_DIR}/output \
        ${COMFYUI_DIR}/custom_nodes \
        ${COMFYUI_DIR}/docker \
    && ln -s /models ${COMFYUI_DIR}/models \
    && ln -s /input ${COMFYUI_DIR}/input \
    && ln -s /output ${COMFYUI_DIR}/output \
    && ln -s /custom_nodes ${COMFYUI_DIR}/custom_nodes

# ---------------------------------------------------------------------------
# Entrypoint and helpers
# ---------------------------------------------------------------------------

COPY docker/entrypoint.sh /entrypoint.sh
COPY docker/scripts/pip_packages.py /opt/pip_packages.py

# Strip CR in case the files were checked out with Windows line endings.
RUN sed -i 's/\r$//' /entrypoint.sh /opt/pip_packages.py \
    && chmod +x /entrypoint.sh \
    && python /opt/pip_packages.py --write-runtime-manifest

ARG GIT_SHA=unknown
ENV COMFYUI_GIT_SHA=${GIT_SHA}
LABEL org.opencontainers.image.revision=${GIT_SHA}

EXPOSE 8188

ENTRYPOINT ["/entrypoint.sh"]
