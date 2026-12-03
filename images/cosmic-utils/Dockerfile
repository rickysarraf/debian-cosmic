# Stage 1: Builder
FROM debian:testing AS builder

ENV DEBIAN_FRONTEND=noninteractive

# 1. Install build dependencies
RUN apt-get update && apt-get install -y \
    build-essential git just cargo rustc pkg-config \
    libpipewire-0.3-dev libspa-0.2-dev libwayland-dev libxkbcommon-dev \
    libinput-dev libseat-dev libudev-dev libgbm-dev libdrm-dev \
    libdbus-1-dev libpam0g-dev libfontconfig-dev libfreetype-dev \
    libpolkit-gobject-1-dev libgudev-1.0-dev libglib2.0-dev \
    libjson-glib-dev libpulse-dev libasound2-dev libssl-dev \
    libflatpak-dev libostree-dev libarchive-dev libgstreamer1.0-dev \
    libgstreamer-plugins-base1.0-dev \
    libgstreamer-plugins-bad1.0-dev libcamera-dev libv4l-dev \
    libevent-dev libyaml-dev libusb-1.0-0-dev libgnutls28-dev \
    libxcb-shape0-dev libxcb-xfixes0-dev libvulkan-dev \
    libfprint-2-dev clang llvm-dev cmake \
    libpixman-1-dev libwayland-bin libdisplay-info-dev libxcb-xinput-dev \
    wayland-protocols extra-cmake-modules scdoc sed make libclang-dev jq \
    gtk-update-icon-cache hicolor-icon-theme bsdextrautils patch libcairo2-dev \
    libpoppler-glib-dev \
    && rm -rf /var/lib/apt/lists/*

# Memory Safety for CI
ENV CARGO_PROFILE_RELEASE_LTO=thin
ENV CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16
ENV LIBCLANG_PATH=/usr/lib/llvm-21/lib

WORKDIR /build
RUN mkdir -p /export/usr

# 2. Clone and Build Curated COSMIC Applet Extensions

# clippy-land (Clipboard manager applet)
COPY patches/0002-clippy-land-desktop-exec-path-and-history-persistence.patch /tmp/
# Pinned commits. The weekly schedule builds this image from main, and a
# floating default branch is what broke cosmic-ext-applet-dict on 2026-11-21
# and 2026-11-28.
RUN git clone --depth 1 https://github.com/k33wee/clippy-land.git && \
    cd clippy-land && \
    git fetch --depth 1 origin 08041b5ca18b7e61796b95825c83b29811947a86 && \
    git checkout --detach 08041b5ca18b7e61796b95825c83b29811947a86 && \
    patch -p1 < /tmp/0002-clippy-land-desktop-exec-path-and-history-persistence.patch && \
    just build-release && just prefix=/export/usr install

# cosmic-ext-applet-dict (embedded sqlite default; optional dictd via dict_server + IPC toggle)
COPY patches/0001-cosmic-ext-applet-dict-localhost-backend-and-ipc-toggle.patch /tmp/
RUN git clone --depth 1 --branch v0.4.1 https://github.com/cosmic-utils/cosmic-ext-applet-dict.git && \
    cd cosmic-ext-applet-dict && \
    patch -p1 < /tmp/0001-cosmic-ext-applet-dict-localhost-backend-and-ipc-toggle.patch && \
    just build-release && just rootdir=/export prefix=/usr install

# cosmic-ext-applet-tempest (Tempest weather forecast applet)
RUN git clone --depth 1 https://github.com/VintageTechie/cosmic-ext-applet-tempest.git && \
    cd cosmic-ext-applet-tempest && \
    git fetch --depth 1 origin 7a355a5d48d2a60d65ab97ff64be45dd2256baec && \
    git checkout --detach 7a355a5d48d2a60d65ab97ff64be45dd2256baec && \
    just build-release && just rootdir=/export prefix=/usr install

# 3. SANitization: Remove fundamental system binaries
RUN rm -f /export/usr/bin/env /export/usr/bin/bash /export/usr/bin/sh /export/usr/bin/dash

# Prepare metadata
RUN mkdir -p /export/usr/lib/extension-release.d && \
    echo 'ID=debian' > /export/usr/lib/extension-release.d/extension-release.cosmic-utils && \
    echo 'SYSEXT_LEVEL=1' >> /export/usr/lib/extension-release.d/extension-release.cosmic-utils

# Stage 2: Packaging (Sysext)
FROM busybox AS sysext
COPY --from=builder /export/usr /usr

# Stage 3: Packaging (.deb)
FROM debian:testing AS deb-packager
RUN apt-get update && apt-get install -y bsdextrautils && rm -rf /var/lib/apt/lists/*
WORKDIR /pkg
COPY --from=builder /export/usr ./usr
# Final safety check: Remove any essential system binaries that might have leaked in
RUN rm -f ./usr/bin/env ./usr/bin/bash ./usr/bin/sh ./usr/bin/dash ./usr/bin/python*
COPY packaging/debian ./DEBIAN
RUN chmod -R 755 ./DEBIAN
# Install changelog and copyright into usr/share/doc as required by Debian policy
RUN mkdir -p ./usr/share/doc/cosmic-utils-monorepo && \
    gzip -9 -c ./DEBIAN/changelog > ./usr/share/doc/cosmic-utils-monorepo/changelog.Debian.gz && \
    cp ./DEBIAN/copyright ./usr/share/doc/cosmic-utils-monorepo/copyright && \
    chmod 644 ./usr/share/doc/cosmic-utils-monorepo/changelog.Debian.gz \
               ./usr/share/doc/cosmic-utils-monorepo/copyright
# Ensure version consistency
RUN dpkg-deb --build . /cosmic-utils-monorepo.deb

# Final stage: just for artifact extraction
FROM busybox
COPY --from=sysext /usr /usr
COPY --from=deb-packager /cosmic-utils-monorepo.deb /cosmic-utils-monorepo.deb

LABEL org.opencontainers.image.source="https://github.com/rickysarraf/debian-cosmic"
LABEL org.opencontainers.image.description="COSMIC Community Utilities (Sidecar Sysext and .deb Package)"
LABEL org.opencontainers.image.licenses="GPL-3.0"

CMD ["sh"]
