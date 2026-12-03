# ComfyUI for the Intel Arc Pro B50

This is a fork of [ComfyUI](https://github.com/Comfy-Org/ComfyUI) tuned for the **Intel Arc Pro B50** (Battlemage), packaged as a Docker image for **Unraid**. It runs on native PyTorch XPU, with no CUDA and no IPEX.

```text
ghcr.io/xavier-hernandez/comfyui-intel-b50:latest
```

The image is rebuilt automatically on every push to the `Intel-Arc-Pro-B50` branch.

> For general ComfyUI documentation (nodes, workflows, models), see the [upstream ComfyUI README](https://github.com/Comfy-Org/ComfyUI#readme) and [docs.comfy.org](https://docs.comfy.org/).

---

## Where this comes from

This branch combines two projects.

| Source | What it provides | License |
| --- | --- | --- |
| [Comfy-Org/ComfyUI](https://github.com/Comfy-Org/ComfyUI) | The application itself. This branch is a fork of it and is kept in sync by merging upstream `master`. | GPL-3.0 |
| [heroeswearkapes/comfyui-intel-xpu](https://github.com/heroeswearkapes/comfyui-intel-xpu) | The Docker setup for Intel Arc on Unraid: Dockerfile, entrypoint, `PIP_PACKAGES` helper and its tests, and the CLI argument reference. Copied into [`docker/`](docker/). | MIT ([docker/LICENSE](docker/LICENSE)) |

### Changes from the original Docker project

- **Built from this repository.** The original image downloads the latest upstream ComfyUI during the build. This image copies the code on this branch instead, so the Intel fixes below are included.
- **Built-in ComfyUI Manager.** The image uses the Manager that ships with ComfyUI (`--enable-manager`, installed from `manager_requirements.txt`). The original cloned the legacy Manager into `custom_nodes`.
- **Workflows and settings survive recreating the container.** ComfyUI's user folder (saved workflows, settings, database) now lives in `/config/user`. In the original image it stayed inside the container.
- **Up-to-date model folders.** Model subfolders are created from this ComfyUI version's own `models/` list, so newer folders such as `audio_encoders` and `latent_upscale_models` are included.
- **Torch stays on the Intel build.** The Intel GPU build of PyTorch is locked while ComfyUI's requirements install, so pip can't replace it with the NVIDIA (CUDA) build from PyPI.
- **Slimmed for Intel.** The image is about 1.8 GB smaller (10.1 GB → 8.3 GB unpacked). Triton's NVIDIA toolchain and comfy_kitchen's CUDA and AMD kernels are removed, and the oneAPI libraries that pip installs two or three times are stored once, as hardlinks.
- **Automated builds.** A GitHub Actions workflow builds the image and publishes it to GitHub Container Registry.

---

## Intel XPU fixes in this branch

### Qwen Image Edit 2509 crash (Qwen VL vision encoder)

**Symptom:** encoding an image with Qwen Image Edit 2509, or any Qwen2.5-VL vision encoder, failed with:

```text
RuntimeError: IntArrayRef contains an int that cannot be represented as a SymInt: -5133761456485746282
```

**Cause:** on Intel XPU, `torch.unique_consecutive` returns invalid values for the vision encoder's window sequence lengths. `torch.split` then receives a garbage length and fails.

**Fix:** in [comfy/text_encoders/qwen_vl.py](comfy/text_encoders/qwen_vl.py), that call now runs on the CPU, and the result moves back to the GPU:

```python
cu_window_seqlens = torch.unique_consecutive(cu_window_seqlens.cpu()).to(cu_window_seqlens.device)
```

The tensor holds only a few numbers, so this costs nothing measurable, and it behaves the same on other GPUs.

> **Note:** `torch.unique_consecutive` is also used in the 3D mesh post-processing nodes (`comfy_extras/mesh3d/postprocess/`). If those nodes fail on XPU with similar errors, it is probably the same bug.

---

## Running the image

### Host requirements

- An Intel Arc Pro B50 working on the host, using the **`xe`** kernel driver
- Docker (Unraid's built-in Docker works)
- The B50's render device, usually `/dev/dri/renderD128`

Check the driver:

```bash
lspci -nnk | grep -A4 -Ei 'VGA|Display'
# look for: Kernel driver in use: xe
```

Find the render device. If the host has more than one GPU, match each device's PCI address against `lspci`:

```bash
ls -la /dev/dri/
for r in /dev/dri/renderD*; do echo "== $r"; udevadm info -q property -n "$r" | grep PCI_SLOT_NAME; done
```

### Pulling the image from GitHub Container Registry

New packages on GitHub Container Registry (GHCR) are **private**. Do one of the following:

- **Make it public:** GitHub → your profile → **Packages** → `comfyui-intel-b50` → **Package settings** → **Change visibility** → Public.
- **Or log in:** create a GitHub personal access token with `read:packages`, then on the host run:
  ```bash
  docker login ghcr.io -u xavier-hernandez
  ```

### Unraid (recommended)

1. **Docker → Add Container**, then turn on **Advanced View** (top right).
2. Fill in the basics:

   | Field | Value |
   | --- | --- |
   | Name | `comfyui-intel-b50` |
   | Repository | `ghcr.io/xavier-hernandez/comfyui-intel-b50:latest` |
   | Network Type | `Bridge` |
   | WebUI | `http://[IP]:[PORT:8188]/` |
   | Extra Parameters | `--ipc=host` |

3. Use **Add another Path, Port, Variable, Label or Device** for each row below:

   | Config Type | Name | Container value | Host value |
   | --- | --- | --- | --- |
   | Port | WebUI | `8188` | `8188` |
   | Device | Intel GPU | — | `/dev/dri/renderD128` (your B50's render node) |
   | Path | Models | `/models` | `/mnt/user/AI/comfyui/models` |
   | Path | Input | `/input` | `/mnt/user/AI/comfyui/input` |
   | Path | Output | `/output` | `/mnt/user/AI/comfyui/output` |
   | Path | Config | `/config` | `/mnt/user/appdata/comfyui-intel-b50/config` |
   | Path | Custom Nodes | `/custom_nodes` | `/mnt/user/appdata/comfyui-intel-b50/custom_nodes` |

   The host paths are suggestions; use any shares you like. You can also add the optional [environment variables](#environment-variables) as **Variable** entries.

4. Click **Apply**, then open the WebUI at `http://UNRAID-IP:8188`.

Unraid saves these settings as a template under **Add Container → Template → User templates**, so you can reinstall it later with the same settings.

### Docker CLI

```bash
docker run -d \
  --name comfyui-intel-b50 \
  --device=/dev/dri/renderD128:/dev/dri/renderD128 \
  --ipc=host \
  -p 8188:8188 \
  -v /mnt/user/appdata/comfyui-intel-b50/config:/config \
  -v /mnt/user/appdata/comfyui-intel-b50/custom_nodes:/custom_nodes \
  -v /mnt/user/AI/comfyui/models:/models \
  -v /mnt/user/AI/comfyui/input:/input \
  -v /mnt/user/AI/comfyui/output:/output \
  --restart unless-stopped \
  ghcr.io/xavier-hernandez/comfyui-intel-b50:latest
```

### Docker Compose

Run these from the repository root (see [docker/docker-compose.yml](docker/docker-compose.yml)):

```bash
docker compose -f docker/docker-compose.yml up -d           # use the published image
docker compose -f docker/docker-compose.yml up -d --build   # build from your checkout
```

### Checking that the GPU is detected

```bash
docker logs -f comfyui-intel-b50
```

A working start looks like this:

```text
XPU available: True
XPU device count: 1
XPU 0: Intel(R) Graphics [...]
...
Device: xpu:0 Intel(R) Graphics
```

---

## Configuration

### Environment variables

| Variable | Default | Purpose |
| --- | --- | --- |
| `COMFYUI_PORT` | `8188` | Port ComfyUI listens on inside the container |
| `ENABLE_MANAGER` | `true` | Start ComfyUI with the built-in Manager (`--enable-manager`). Set `false` to turn it off. |
| `CLI_ARGS` | *(empty)* | Extra ComfyUI arguments, for example `--reserve-vram 1` |
| `PIP_PACKAGES` | *(empty)* | Extra Python packages to install at startup, for example `opencv-python imageio_ffmpeg` |
| `HF_TOKEN` | *(empty)* | Hugging Face access token for gated or private models. Used by `hf` and by any node that downloads from Hugging Face. See [Hugging Face token](#hugging-face-token). |

`CLI_ARGS` and `PIP_PACKAGES` are split like a shell command line (quotes work; variables and globs are not expanded). The pip download cache lives in `/config/pip-cache`, so recreating the container doesn't download everything again. For the full details, see the [original project's notes](https://github.com/heroeswearkapes/comfyui-intel-xpu#additional-python-packages).

All ComfyUI arguments are listed in [docker/docs/comfyui-cli-arguments.md](docker/docs/comfyui-cli-arguments.md), or run:

```bash
docker exec comfyui-intel-b50 python /opt/ComfyUI/main.py --help
```

### Suggested arguments for the B50 (16 GB)

Start with no extra arguments. If you run out of VRAM on large models such as Qwen Image, Flux or video models, try these in order:

| `CLI_ARGS` | Effect |
| --- | --- |
| `--reserve-vram 1` | Leaves about 1 GB free for the driver and display |
| `--cpu-vae` | Runs the VAE on the CPU (slower decode, saves VRAM) |
| `--lowvram` | Moves text encoders to the CPU |
| `--disable-smart-memory` | Unloads models to system RAM between runs |

ComfyUI's DynamicVRAM feature only runs on NVIDIA and AMD cards, so DynamicVRAM options (`--vram-headroom`, `--enable-dynamic-vram`, `--disable-dynamic-vram`) do nothing on the B50. It uses ComfyUI's standard model loading instead.

### Performance tips for 16 GB

Example timings on the B50 with **Qwen Image Edit 2509** (fp8 model, fp8 Qwen2.5-VL 7B text encoder, 4-step LoRA):

| | Time |
| --- | --- |
| First run after starting | ~93 s (loading from disk and compiling GPU kernels for the first time) |
| Later runs | ~45 s, of which ~28 s is sampling (~7 s/step) |

The fp8 model is about 19.5 GB, so it doesn't fit in 16 GB. About 5.7 GB stays in system RAM and is streamed to the GPU on **every step**. Each new prompt also loads the 7.9 GB text encoder, which first pushes part of the main model out of VRAM. That shuffling costs roughly 15–20 s per run.

Things to try:

1. **Use a smaller GGUF version of the model** (Q4 / Q5, roughly 11–13 GB) with the [ComfyUI-GGUF](https://github.com/city96/ComfyUI-GGUF) custom node. It can fit almost entirely in VRAM. Quality drops slightly; compare the speed on your own workflow.
2. **Try the comfy_kitchen Triton backend** with `CLI_ARGS=--enable-triton-backend`. ComfyUI leaves it off by default, and it's experimental on Intel. Compare s/it before and after, and remove it if you get errors.
3. **Reuse the same prompt and input image.** ComfyUI caches the text encoder output and skips reloading it.
4. **Give the host plenty of RAM.** Offloaded model weights live there. 32 GB is a sensible minimum for Qwen Image or Flux on this card.

### Volumes

| Container path | Contents |
| --- | --- |
| `/models` | Models. Standard subfolders (`checkpoints`, `diffusion_models`, `text_encoders`, `vae`, `loras`, …) are created automatically. |
| `/input` | Input images |
| `/output` | Generated output |
| `/custom_nodes` | Custom nodes, kept across image updates |
| `/config` | `user/` (workflows, settings, database) and `pip-cache/` |

---

## Downloading models

The image includes the Hugging Face CLI (`hf`) and `aria2c`.

```bash
# Hugging Face
docker exec comfyui-intel-b50 \
  hf download stabilityai/stable-diffusion-xl-base-1.0 \
  sd_xl_base_1.0.safetensors \
  --local-dir /models/checkpoints
# Note: --local-dir keeps the repo's folder structure; files inside
# subfolders (e.g. split_files/...) must be moved up afterwards.

# Any URL, resumable, 8 connections
docker exec comfyui-intel-b50 \
  aria2c -c -x 8 -s 8 -d /models/checkpoints "MODEL_DOWNLOAD_URL"
```

### Hugging Face token

Some models (for example FLUX.1-dev or Stable Diffusion 3.5) are **gated**: you have to accept their license on huggingface.co, and downloads need a token. Public models work without one.

1. Create a **Read** token at [huggingface.co/settings/tokens](https://huggingface.co/settings/tokens), and accept the license on each gated model's page.
2. Give it to the container as `HF_TOKEN`:
   - **Unraid:** in the container's settings, **Add another Path, Port, Variable…** → Config Type **Variable**, Key `HF_TOKEN`, Value `hf_...`. Unraid lets you mask the value.
   - **Docker Compose:** create `docker/.env` next to the compose file, containing:
     ```text
     HF_TOKEN=hf_your_token_here
     ```
     `docker/.env` is git-ignored, so the token never ends up in the repository.
   - **Docker CLI:** add `-e HF_TOKEN=hf_...` to `docker run`.
3. Check it works:
   ```bash
   docker exec comfyui-intel-b50 hf auth whoami
   ```

Never put the token in the Dockerfile, the compose file or anything else you commit, and never bake it into the image.

---

## Updating

ComfyUI is part of the image. **Don't update ComfyUI from the Manager** (it reports "isn't a git repo"; that's expected). To update:

- **Unraid:** Docker tab → **Check for Updates** → **Apply Update**.
- **CLI:** `docker pull ghcr.io/xavier-hernandez/comfyui-intel-b50:latest`, then recreate the container with the same volumes.

Every image also has fixed tags, so you can roll back:

```text
ghcr.io/xavier-hernandez/comfyui-intel-b50:<short-sha>
ghcr.io/xavier-hernandez/comfyui-intel-b50:YYYY.MM.DD-<sha>
```

### Pulling in new upstream ComfyUI releases

```bash
git checkout Intel-Arc-Pro-B50
git fetch upstream          # upstream = https://github.com/Comfy-Org/ComfyUI.git
git merge upstream/master
git push origin Intel-Arc-Pro-B50   # triggers a new image build
```

This README replaces upstream's, so `README.md` may conflict when you merge. Keep this version when it does.

---

## Troubleshooting

**`XPU available: False`**

```bash
docker exec comfyui-intel-b50 ls -la /dev/dri
docker exec comfyui-intel-b50 python -c 'import torch; print(torch.__version__, torch.xpu.is_available(), torch.xpu.device_count())'
```

- The render device must be passed in (`--device /dev/dri/renderD128`), and it must be the B50's node.
- The host must use the `xe` driver (`lspci -nnk`).

**Out of memory / `Device_Lost`:** try the [suggested arguments](#suggested-arguments-for-the-b50-16-gb), or use smaller (fp8 / GGUF) model variants.

**Custom node errors:** nodes that need CUDA, NVIDIA-only libraries, CUDA-only Triton kernels or NVIDIA Flash Attention won't work on Intel GPUs.

**`IntArrayRef ... SymInt` error with Qwen models:** make sure you're on an image built after the [Qwen VL fix](#qwen-image-edit-2509-crash-qwen-vl-vision-encoder).

**Slow generation or `loaded partially ... offloaded` in the log:** the model doesn't fit in VRAM. See [Performance tips for 16 GB](#performance-tips-for-16-gb).

**`Blocked by policy: /opt/ComfyUI/custom_nodes/comfyui-manager`:** a copy of the old standalone ComfyUI-Manager is in your custom nodes folder, for example from running the original comfyui-intel-xpu image on the same volume. This image uses the Manager built into ComfyUI, so the old copy is ignored. Delete it from the host path you mapped to `/custom_nodes`:

```bash
rm -rf /mnt/user/appdata/comfyui-intel-b50/custom_nodes/comfyui-manager
```

### Harmless log messages

You can ignore these:

| Message | Why it appears |
| --- | --- |
| `Could not autodetect AIMDO implementation, assuming Nvidia` | AIMDO powers DynamicVRAM, which only runs on NVIDIA and AMD. On Intel, ComfyUI uses standard model loading. |
| `Found comfy_kitchen backend cuda/hip/ascend: {'available': False ...}` | Backends for other vendors' GPUs. On Intel, comfy_kitchen uses its `eager` backend (and `triton`, if enabled). |
| `Found comfy_kitchen backend triton: {... 'disabled': True ...}` | Off by default. See [Performance tips](#performance-tips-for-16-gb). |
| `The matrix sharing feature has been disabled because the matrix-nio dependency is not installed` | An optional Manager sharing feature. Add `matrix-nio` to `PIP_PACKAGES` if you want it. |
| `No OpenGL_accelerate module loaded` | Optional speed-up for the OpenGL package; not used for generation. |
| `setup plugin alembic.autogenerate...` | Database setup at startup. |
| `UserWarning: Can't initialize Level Zero Sysman` | Only GPU monitoring is unavailable; the GPU itself works. Appears when the container can't read the GPU's monitoring interface. |
| `model weight dtype torch.float8_e4m3fn, manual cast: torch.bfloat16` | The B50 has no native fp8 math, so fp8 weights are converted to bf16 as they're used. This is expected. |

---

## Building and CI

Build locally from the repository root:

```bash
docker build -f docker/Dockerfile -t comfyui-intel-b50 .
```

[.github/workflows/docker-intel-b50.yml](.github/workflows/docker-intel-b50.yml) runs on every push to `Intel-Arc-Pro-B50` (or by hand from the Actions tab). It:

1. Runs the `PIP_PACKAGES` helper tests and checks `entrypoint.sh` syntax.
2. Builds the image for `linux/amd64` with layer caching.
3. Pushes it to `ghcr.io/xavier-hernandez/comfyui-intel-b50` with the tags `latest`, `<short-sha>` and `YYYY.MM.DD-<sha>`.

Upstream ComfyUI's own checks (for example ruff linting) also run on pushes.

### Repository layout for this fork

```text
docker/
├── Dockerfile               image build (context = repo root)
├── entrypoint.sh            startup: GPU check, folders, pip packages, launch
├── docker-compose.yml
├── scripts/pip_packages.py  PIP_PACKAGES installer with persistent cache
├── tests/                   helper tests (Linux only)
├── docs/                    ComfyUI CLI argument reference
└── LICENSE                  MIT license of the original Docker project
.dockerignore
.github/workflows/docker-intel-b50.yml
```

---

## License

- ComfyUI and this fork's changes to it: [GPL-3.0](LICENSE).
- Docker files adapted from [heroeswearkapes/comfyui-intel-xpu](https://github.com/heroeswearkapes/comfyui-intel-xpu): MIT, see [docker/LICENSE](docker/LICENSE).

This is an independent community build, not an official ComfyUI, Intel, PyTorch or Unraid project.
