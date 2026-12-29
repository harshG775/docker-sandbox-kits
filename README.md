# docker-sandbox

Reusable [Docker Sandboxes](https://docs.docker.com/sandboxes/) setup for this
machine. Sandboxes are unchanged unless you opt in to a kit: plain
`sbx create` does not install anything from this repository.

The first kit is [`kits/blood`](kits/blood/README.md), a v3 mixin that adds the
[Blood](https://blood-lang.org) language toolchain (compiler, standard store,
Clang/lld), its bundled agent skill, and concise agent guidance to any Linux
agent workload.

## Layout

```text
.
├── README.md
├── sbxenv.yaml              # optional declarative environment (`sbx env`)
├── kits/
│   └── blood/               # v3 mixin: Blood toolchain
│       ├── blood.yaml       # descriptor: args, provides, capabilities
│       ├── blood.dockerfile
│       └── README.md        # kit design, capabilities, updating
└── workspace/               # local workspace, mounted into sandboxes
```

Add future toolkits as sibling directories, e.g. `kits/node-tools/` with
`node-tools.yaml` + `node-tools.dockerfile`, and opt in per sandbox.

## Quick start

Run commands from this directory.

```sh
# Normal sandboxes, no kits. --name is optional: sbx derives
# <agent>-<workspace> (opencode-workspace, claude-workspace, ...).
sbx create opencode ./workspace
sbx create claude ./workspace

# Sandbox with the Blood toolchain
sbx create --name blood-opencode --kit ./kits/blood opencode ./workspace
sbx create --name blood-claude --kit ./kits/blood claude ./workspace

# Add the kit to an existing sandbox (interactive: approve the added egress grants)
sbx kit add harsh-dev ./kits/blood

# Or use the project environment in sbxenv.yaml (defaults to opencode)
sbx env run
sbx env run --env-arg agent=claude
sbx env exec -- blood --version
```

`--name` is optional everywhere: pass it to pick a stable name, to keep two
sandboxes for the same agent and workspace, or to reattach with
`sbx run --name <name> ...`. `sbx run` creates the sandbox if needed and
attaches; `sbx create` only creates it.

Verify a composed sandbox:

```sh
sbx exec blood-opencode -- sh -c 'blood --version && clang --version | head -1'
sbx exec blood-opencode -- sh -c 'cd /home/agent && blood new app && cd app && blood test'
```

The first create of a sandbox with the kit takes roughly 1–2 minutes because
the kit's install hook runs `apt-get install clang lld` inside that new
sandbox. Later starts are immediate. The Blood release itself is downloaded
and built once and cached by the shared `sbx-kit-builder` sandbox.

To remove the kit builder cache and its disk use:

```sh
sbx kit builder rm
```

## Choosing a Blood version

Pass the kit argument at create/add time, or change the default in
`kits/blood/blood.yaml`:

```sh
sbx kit inspect ./kits/blood --kit-arg version=0.0.26
sbx create --name blood-work --kit ./kits/blood --kit-arg version=0.0.26 opencode ./workspace
```

The descriptor's `version` arg is passed to the build as `BLOOD_VERSION` and
the release archive is verified against the release's `SHA256SUMS.txt`.
Because it is a build arg, changing it rebuilds the kit on the next
create/add. In `sbxenv.yaml`, use `--env-arg bloodVersion=X.Y.Z`.

## Documentation

- [kits/blood/README.md](kits/blood/README.md) — how the Blood kit is built and
  composed, its capabilities and arguments, workload requirements, and how to
  update it.

## Notes

- `workspace/` is gitignored except for `.gitkeep`; `workspace/text.txt` and
  other files there are local sandbox data. The existing `harsh-dev` sandbox
  mounts this directory.
- `sbx env` / `sbxenv.yaml` and `sbx kit add` are experimental or deprecated
  in `sbx` v0.57.0; plain `sbx create --kit ...` is the primary path.
