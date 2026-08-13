#!/bin/sh
# Create the isolated compatibility environment and install binary wheels.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PYTHON_BIN=${1:-}
ENV_DIR=${2:-"$ROOT/.venv"}

if [ -z "$PYTHON_BIN" ]; then
    for candidate in python3.12 python3.11 python3; do
        if command -v "$candidate" >/dev/null 2>&1; then
            PYTHON_BIN=$(command -v "$candidate")
            break
        fi
    done
fi
if [ -z "$PYTHON_BIN" ]; then
    echo "No Python 3.11/3.12/3 executable found; pass one explicitly." >&2
    exit 2
fi

if command -v uv >/dev/null 2>&1 && [ "${USE_UV:-0}" = "1" ]; then
    uv venv "$ENV_DIR" --python "$PYTHON_BIN"
    uv pip install --python "$ENV_DIR/bin/python" --only-binary=:all: \
        -r "$ROOT/requirements-py39-lock.txt"
else
    "$PYTHON_BIN" -m venv "$ENV_DIR"
    ENV_PYTHON="$ENV_DIR/bin/python"
    "$ENV_PYTHON" -m pip install --only-binary=:all: \
        -r "$ROOT/requirements-py39-lock.txt"
fi

if [ -z "${ENV_PYTHON:-}" ]; then ENV_PYTHON="$ENV_DIR/bin/python"; fi
echo "Environment ready: $ENV_PYTHON"
"$ENV_PYTHON" --version
"$ENV_PYTHON" -m pip list --format=freeze | \
    grep -E '^(accelerate|gymnasium|lightning|numpy|stable-baselines3|tensorboard|torch|transformers)==' || true
