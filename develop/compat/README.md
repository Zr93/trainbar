# TrainBar framework compatibility matrix

This directory is an isolated, reproducible smoke matrix for the four common
training integrations that TrainBar should observe:

1. native PyTorch `SummaryWriter` / TensorBoard;
2. Hugging Face `transformers.Trainer` with a locally defined tiny
   `PreTrainedModel`;
3. PyTorch Lightning `Trainer` with `TensorBoardLogger`;
4. Stable-Baselines3 PPO with a local Gymnasium environment.

Every case uses synthetic CPU data, only a few optimizer steps, and no
`from_pretrained`, dataset hub, checkpoint download, or network fetch during a
run. Each case also uses the existing `sdk/python` monitor read-only and sends
events to a temporary macOS `AF_UNIX` datagram owned by the parent harness.

## Environment

The checked-in `requirements-py39-lock.txt` is the fully pinned macOS
arm64/Python 3.9 environment captured from the successful run;
`requirements-py39.txt` is the shorter top-level dependency list, and
`requirements.txt` includes the full lock. On a machine with Python 3.11 or
3.12, pass the interpreter explicitly; the versions are intentionally old
enough to retain the Python 3.9 floor.

```bash
cd develop/compat
./scripts/bootstrap.sh /usr/bin/python3 .venv39
```

If `uv` is available, set `USE_UV=1`. The bootstrap script uses binary wheels
only and reports the exact interpreter and installed versions. The local
`.venv*` directory is ignored by Git.

## Run the matrix

```bash
./scripts/run_matrix.sh
# or choose an interpreter/output location explicitly:
./.venv39/bin/python run_compat.py --python .venv39/bin/python --strict
```

The harness runs each case in a subprocess, captures stdout/stderr, validates
the SDK datagrams against the Swift `MonitorEvent` schema, and writes:

```text
results/<UTC-stamp>/summary.json
results/<UTC-stamp>/summary.md
results/<UTC-stamp>/<case>/result.json
results/<UTC-stamp>/<case>/tensorboard/...
```

`--case` may be repeated to run a subset. `--strict` returns non-zero unless
every selected case is `passed`; missing frameworks are reported as
`blocked`, not silently skipped. Use `--timeout` to change the per-case wall
clock limit.

The pure-stdlib harness tests can be run without the framework packages; they
also cover the local Unix transport and event validation:

```bash
./.venv39/bin/python -m unittest discover -s tests -v
```

If the built Swift probe is available at `../../.build/manual/tensorboard-probe`,
run it against a generated TensorBoard directory for an additional parser
check. The probe is deliberately separate from the Python matrix so a broken
Swift toolchain does not turn a successful Python compatibility run into a
false pass.

For the checked run, the convenience wrapper was:

```bash
./scripts/probe_tensorboard_matrix.sh results/20260811T235933Z
```

The native reader validation for that run is recorded in
`results/20260811T235933Z/swift-reader-validation.md`.

## Current local verification

On the reference machine (Darwin arm64, Python 3.9.6), the isolated `.venv39`
was installed from binary wheels and all four cases completed successfully:

| Package | Version |
| --- | ---: |
| torch | 2.2.2 |
| tensorboard | 2.17.1 |
| transformers | 4.45.2 |
| accelerate | 0.34.2 |
| lightning | 2.4.0 |
| pytorch-lightning (transitive) | 2.6.0 |
| stable-baselines3 | 2.3.2 |
| gymnasium | 0.29.1 |
| numpy | 1.26.4 |

The generated `summary.json` is the evidence artifact; do not replace its
numbers with estimates. See `RESULT_SCHEMA.md` for the status and validation
contract.
