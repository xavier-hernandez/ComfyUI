# ComfyUI Docker image for the Intel Arc Pro B50

Docker image that runs **this branch** (`Intel-Arc-Pro-B50`) of ComfyUI with native PyTorch XPU acceleration on an Intel Arc Pro B50 (Battlemage), aimed at Unraid.

Adapted from [heroeswearkapes/comfyui-intel-xpu](https://github.com/heroeswearkapes/comfyui-intel-xpu) (MIT, see [LICENSE](LICENSE)). Differences from the original:

- The image is built from this repository's source, not from a fresh clone of upstream ComfyUI, so custom changes on this branch are included.
- ComfyUI Manager is the one built into ComfyUI (`--enable-manager`, from `manager_requirements.txt`) instead of a git clone into `custom_nodes`.
- Saved workflows, settings and the ComfyUI database live in `/config/user`, so they survive container recreation.
- Model subfolders are created from this ComfyUI version's `models/` folder list.
- Torch is pinned to the XPU build while ComfyUI's requirements are installed, so pip can't swap in a CUDA build.

## Image

Built by [.github/workflows/docker-intel-b50.yml](../.github/workflows/docker-intel-b50.yml) on every push to `Intel-Arc-Pro-B50` and published to GitHub Container Registry:

```text
ghcr.io/xavier-hernandez/comfyui-intel-b50:latest
ghcr.io/xavier-hernandez/comfyui-intel-b50:<short-sha>
ghcr.io/xavier-hernandez/comfyui-intel-b50:YYYY.MM.DD-<sha>
```

## Unraid

1. Copy [unraid/comfyui-intel-b50.xml](unraid/comfyui-intel-b50.xml) to `/boot/config/plugins/dockerMan/templates-user/my-comfyui-intel-b50.xml` on the Unraid server.
2. In **Docker → Add Container**, pick `ComfyUI-Intel-B50` from the template list.
3. Check the **Intel GPU** device (default `/dev/dri/renderD128`) and the paths, then **Apply**.
4. Open `http://UNRAID-IP:8188`.

The host must use the `xe` kernel driver for the B50:

```bash
lspci -nnk | grep -A4 -Ei 'VGA|Display'
```

If the image is private on GHCR, either make the package public (GitHub → your profile → Packages → `comfyui-intel-b50` → Package settings) or log Unraid in to `ghcr.io` with a personal access token that has `read:packages`.

## Docker CLI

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

## Docker Compose

See [docker-compose.yml](docker-compose.yml). From the repository root:

```bash
docker compose -f docker/docker-compose.yml up -d           # published image
docker compose -f docker/docker-compose.yml up -d --build   # build locally
```

## Building locally

The build context is the repository root:

```bash
docker build -f docker/Dockerfile -t comfyui-intel-b50 .
```

## Environment variables

| Variable | Default | Purpose |
| --- | --- | --- |
| `COMFYUI_PORT` | `8188` | Port ComfyUI listens on |
| `ENABLE_MANAGER` | `true` | Start ComfyUI with `--enable-manager` |
| `CLI_ARGS` | empty | Extra ComfyUI arguments, split with `shlex` (for example `--reserve-vram 1`) |
| `PIP_PACKAGES` | empty | Extra pip packages installed at startup; downloads are cached in `/config/pip-cache` |

Full list of ComfyUI arguments: [docs/comfyui-cli-arguments.md](docs/comfyui-cli-arguments.md), or `docker exec comfyui-intel-b50 python /opt/ComfyUI/main.py --help`.

Details of how `PIP_PACKAGES` caching works are in the [original project's README](https://github.com/heroeswearkapes/comfyui-intel-xpu#additional-python-packages).

## Volumes

| Container path | Contents |
| --- | --- |
| `/models` | Models (subfolders created automatically) |
| `/input` | Input images |
| `/output` | Generated output |
| `/custom_nodes` | Custom nodes |
| `/config` | `user/` (workflows, settings, database) and `pip-cache/` |

## Updating

ComfyUI is part of the image. Don't update it from Manager; pull the new image and recreate the container. To pick up upstream ComfyUI changes, merge `master` from Comfy-Org/ComfyUI into this branch and push.

## Troubleshooting

The container log should show:

```text
XPU available: True
XPU 0: Intel(R) Graphics [...]
```

If it says `XPU available: False`:

```bash
docker exec comfyui-intel-b50 ls -la /dev/dri
docker exec comfyui-intel-b50 python -c 'import torch; print(torch.__version__, torch.xpu.is_available())'
```

## Helper tests

Linux only (they read `/etc/os-release` and `dpkg`). From `docker/`:

```bash
python3 -B -m unittest discover -s tests -v
bash -n entrypoint.sh
```
