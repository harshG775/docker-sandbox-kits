# blood kit

A Docker Sandboxes **v3 mixin** (`blood.yaml` + `blood.dockerfile`) that adds
the [Blood](https://github.com/anomalyco/blood) language toolchain to any
Debian/Ubuntu-based agent workload. It is opt-in per sandbox: a plain
`sbx create` sandbox is unaffected.

## Files

| File | Purpose |
|---|---|
| `blood.yaml` | Descriptor: args, `provides: blood@<version>`, network policy, lifecycle install hook, bundled skill and agent context. |
| `blood.dockerfile` | Builds the overlay: downloads the Blood release archive for `TARGETARCH`, verifies it against the release `SHA256SUMS.txt`, stages `/opt/blood` and `/usr/local/bin/blood{,-dev}` in a build stage, then copies only that tree onto `scratch`. |

## How composition works

`sbx` composes the mixin on top of the workload in two parts:

1. **Overlay** — `/opt/blood/{blood,blood-dev,std-store,share,...}` and two
   absolute symlinks in `/usr/local/bin`. Blood resolves `std-store` next to
   its binary, so the archive layout stays together. The archive needs glibc
   >= 2.27 and the overlay ships no shared libraries, so it lands cleanly on
   DHI Debian 13 and Ubuntu-based workloads alike. A build-time smoke run
   checks `blood --version` matches the requested release when the build
   platform matches the target architecture.
2. **Lifecycle `install` hook** — runs once per sandbox at create as root in
   the composed workload:
   ```sh
   apt-get update || true
   apt-get install -y --no-install-recommends clang lld
   ```
   Clang and lld are Debian/Ubuntu packages that must link against the
   workload's own libc, headers and dpkg database; they cannot travel in an
   overlay built from another base. `lld` is installed alongside `clang` as
   Blood's linker.

## Capabilities

- `network-policy@1`
  - `install.allow`: `deb.debian.org`, `security.debian.org`,
    `archive.ubuntu.com`, `security.ubuntu.com`, `ports.ubuntu.com`, `dhi.io`
    (apt mirrors used by the install hook).
  - `runtime.allow`: `github.com`, `api.github.com`, `codeload.github.com`,
    `*.githubusercontent.com` (`.Blood` packages, `blood toolchain install`,
    `blood update`).
- `lifecycle@1` — installs `clang` and `lld`. The hook declares the apt proxy
  environment variables; it needs `apt-get` and exits with an explanatory
  message on non-apt workloads.
- `agent-skill@1` (optional) — `path: /opt/blood/share/skill`, bundled skill
  name `blood`. Agents that expose a skills destination receive the complete
  Blood skill (`SKILL.md`, `references/`, `examples/`); workloads without one
  skip it without failing composition.
- `agent-context@1` + `agent-context@2` (optional, shared body; `@1` uses
  `content`, `@2` adds `delivery: <context_delivery>`) — concise guidance
  covering the install location, bundled skill, `blood guide`, the
  `blood test` / `blood check` / `blood lint` / `blood build` loop, and the
  pre-alpha caveat.

## Arguments

| Arg | Default | Notes |
|---|---|---|
| `version` | `0.0.26` | Blood release (`buildArg: BLOOD_VERSION`). Must be `MAJOR.MINOR.PATCH`; checksum comes from the release's `SHA256SUMS.txt`. |
| `context_delivery` | `progressive` | `progressive` or `inline`; passed to `agent-context@2`. |

## Use

From the repository root:

```sh
sbx kit inspect ./kits/blood
sbx create --name my-dev --kit ./kits/blood opencode ./workspace
sbx create --name my-dev --kit ./kits/blood claude ./workspace
sbx kit add existing-sandbox ./kits/blood
```

After creation:

```sh
sbx exec my-dev -- blood --version
sbx exec my-dev -- sh -c 'cd /home/agent && blood new app && cd app && blood test'
```

## Verified

Tested with `sbx` v0.57.0 on the `shell`, `opencode` and `claude` workloads
(DHI Debian 13, Clang/LLD 19.1.7):

- `blood --version` reports `blood 0.0.26`.
- `blood new app` → `blood test` → `blood check` → `blood lint` →
  `blood build` passes, and the built binary runs.
- `blood pkg add regex` / `blood pkg lock` fetch a `.Blood` package under the
  kit's runtime network policy.
- The bundled `blood` skill is linked into opencode's and Claude's skills
  directories, and the progressive context appears in each agent's
  `kits-agent-context/blood.md`.

## Requirements and limits

- **Workload:** Debian/Ubuntu-based with `apt-get`. The built-in `claude`,
  `codex`, `opencode` and `shell` workloads qualify. Alpine/musl is not
  supported by Blood's prebuilt binaries; other non-apt workloads fail with
  a clear hook error.
- **Architecture/CPU:** release archives exist for `linux-x86_64` (needs
  x86-64-v3: Haswell/Zen+) and `linux-arm64`. The Dockerfile maps
  `TARGETARCH` `amd64`/`arm64`; other architectures fail the build.
- **Blood is pre-alpha:** its crypto and TLS packages are unaudited.
- **Updating Blood:** change the `version` default or pass
  `--kit-arg version=X.Y.Z`, then create/add the sandbox again. The local
  kit source is rebuilt by `sbx-kit-builder` when its files change. Use
  `sbx kit builder history` / `sbx kit builder rm` if a stale build is
  suspected.
