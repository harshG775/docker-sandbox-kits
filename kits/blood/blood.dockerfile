# syntax=docker/dockerfile:1
# Stage the Blood release archive under /out/opt/blood and copy only that tree
# onto scratch, so the overlay lands on any Linux workload with glibc >= 2.27
# (the floor of the prebuilt Blood binaries) without touching the workload's
# dpkg database, shared libraries or /home. Clang and lld cannot travel this
# way; the kit's lifecycle hook installs them in the workload at create.
FROM dhi.io/debian-base:trixie-dev AS build
ARG TARGETARCH
ARG BLOOD_VERSION
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*

# Blood publishes one archive per architecture, named after the Go/LLVM arch
# rather than TARGETARCH (amd64 -> x86_64, arm64 -> arm64), plus SHA256SUMS.
# Verify the archive against those checksums before extracting anything.
RUN set -eux; \
    case "$TARGETARCH" in \
      amd64) blood_arch=x86_64 ;; \
      arm64) blood_arch=arm64 ;; \
      *) echo "blood: unsupported architecture '$TARGETARCH' (need amd64 or arm64)" >&2; exit 1 ;; \
    esac; \
    base="https://github.com/anomalyco/blood/releases/download/v${BLOOD_VERSION}"; \
    archive="blood-${BLOOD_VERSION}-linux-${blood_arch}.tar.gz"; \
    mkdir -p /out/opt/blood /out/usr/local/bin /tmp/blood; \
    curl -fsSL --retry 3 -o /tmp/blood/SHA256SUMS.txt "${base}/SHA256SUMS.txt"; \
    curl -fsSL --retry 3 -o "/tmp/blood/${archive}" "${base}/${archive}"; \
    (cd /tmp/blood && awk -v f="${archive}" '$2 == f { print }' SHA256SUMS.txt | sha256sum -c -); \
    tar -xzf "/tmp/blood/${archive}" -C /out/opt/blood; \
    rm -rf /tmp/blood; \
    chmod 0755 /out/opt/blood/blood; \
    test -s /out/opt/blood/std-store/sysroot.k2; \
    test -f /out/opt/blood/share/skill/SKILL.md; \
    ln -s /opt/blood/blood /out/usr/local/bin/blood; \
    if [ -f /out/opt/blood/blood-dev ]; then \
      chmod 0755 /out/opt/blood/blood-dev; \
      ln -s /opt/blood/blood-dev /out/usr/local/bin/blood-dev; \
    fi; \
    # Smoke-run the staged binary when the build platform matches; a cross
    # build cannot execute the target binary here.
    if [ "$TARGETARCH" = "$(dpkg --print-architecture)" ]; then \
      out=$(/out/opt/blood/blood --version); \
      printf '%s\n' "$out"; \
      case "$out" in \
        "blood ${BLOOD_VERSION}"|"blood ${BLOOD_VERSION} "*) ;; \
        *) echo "unexpected blood --version output" >&2; exit 1 ;; \
      esac; \
    fi

# Release tarballs carry the packer's uid; an overlay lands on an unknown base
# where that uid may be a real account. Hand the whole tree to root.
RUN chown -R 0:0 /out

# The overlay: Blood plus two launcher symlinks under /opt and /usr/local.
FROM scratch
COPY --from=build /out /
