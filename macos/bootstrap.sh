#!/bin/bash
# Invoked by the user from the setup panel. Does not change any agent settings.
set -euo pipefail
umask 077
cd "$(dirname "$0")"
resources="$PWD"
export YINYUE_HOME="${YINYUE_HOME:-$HOME/.local/share/yinyue-voice}"
runtime="$YINYUE_HOME/app"
mkdir -p "$runtime/yinyue_assets"
cd "$runtime"
export UV_PYTHON_INSTALL_DIR="$runtime/python"
export UV_PROJECT_ENVIRONMENT="$runtime/.venv"
export UV_NO_CONFIG=1 UV_NO_PROGRESS=1 UV_LINK_MODE=copy
unset VIRTUAL_ENV PYTHONPATH PYTHONHOME
tmp=$(mktemp -d "$runtime/.install.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT

if [[ ! -x ./uv ]]; then
    echo "正在下载并校验 uv"
    /usr/bin/curl --fail --show-error --silent --location --retry 3 --connect-timeout 30 --max-time 300 \
        --proto '=https' --proto-redir '=https' \
        https://github.com/astral-sh/uv/releases/download/0.12.10/uv-aarch64-apple-darwin.tar.gz \
        -o "$tmp/uv.tar.gz"
    (cd "$tmp" && echo "51c6170e8e3a01cef9f33b94f582b7b81ac65046f55d40afb35f9cff5a68c179  uv.tar.gz" | /usr/bin/shasum -a 256 -c -)
    /usr/bin/tar -xzf "$tmp/uv.tar.gz" -C "$tmp" uv-aarch64-apple-darwin/uv
    mv "$tmp/uv-aarch64-apple-darwin/uv" ./uv
fi
echo "正在安装 Python 和语音依赖"
for name in pyproject.toml uv.lock README.md; do
    cp "$resources/$name" "$name"
done
./uv sync --frozen --managed-python --python 3.13 --no-install-project --no-build
for name in yinyue_assets/{__init__.py,reference.wav,transcript.txt} yinyue.py; do
    cp "$resources/$name" "$name.tmp"
    mv "$name.tmp" "$name"
done
echo "正在准备银月模型"
.venv/bin/python -B yinyue.py setup --reuse
.venv/bin/python -B yinyue.py hook-command > command.txt.tmp
mv command.txt.tmp command.txt
cp "$resources/version.txt" version.txt
echo "银月已就绪"
