# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
# Stellarium for Unraid on LinuxServer.io's baseimage-selkies, streamed to the
# browser as H.264 video. Stellarium is a real-time OpenGL planetarium, a
# continuously rendered sky you pan, zoom and time-scrub, which is the kind of
# interactive workload that stutters over noVNC and stays smooth as video.
#
# The base is Debian trixie, which carries `stellarium` in main for amd64 and
# arm64, so apt is the simplest source and brings trixie's security updates
# along.

# renovate: datasource=docker depName=ghcr.io/linuxserver/baseimage-selkies
ARG BASE_TAG=debiantrixie@sha256:6a79ef677c8d6e16fd6513bff6eb7d6069075171c4cf5bac22b76b7b907746b3
FROM ghcr.io/linuxserver/baseimage-selkies:${BASE_TAG}

LABEL maintainer="junkerderprovinz"
LABEL org.opencontainers.image.title="stellarium"
LABEL org.opencontainers.image.description="Stellarium for Unraid with a Selkies web desktop: the open-source planetarium in your browser, no VNC client"
LABEL org.opencontainers.image.source="https://github.com/junkerderprovinz/stellarium"
LABEL org.opencontainers.image.licenses="AGPL-3.0-only"
LABEL org.opencontainers.image.vendor="junkerderprovinz"
LABEL homepage.group="Tools" \
      homepage.name="Stellarium" \
      homepage.icon="https://raw.githubusercontent.com/junkerderprovinz/unraid-apps/main/stellarium/icon.png" \
      homepage.description="Planetarium in the browser" \
      glance.name="Stellarium" \
      glance.icon="https://raw.githubusercontent.com/junkerderprovinz/unraid-apps/main/stellarium/icon.png" \
      glance.description="Planetarium in the browser"

# TITLE feeds the PWA manifest; SELKIES_UI_TITLE is the visible tab/sidebar
# title of the Selkies web client. Selkies will not start with basic auth on and
# no password, so SELKIES_ENABLE_BASIC_AUTH=false keeps the no-login default;
# Selkies still asks for HTTP basic auth once a real CUSTOM_USER/PASSWORD is
# set.
#
# RESTART_APP=true has the Selkies window manager run the autostart again once
# Stellarium has exited; otherwise closing it leaves an empty black screen until
# the container restarts. The image runs a single app, so
# SELKIES_SESSION_SWITCH takes the switch to the Selkies desktop shell out of
# the window menus. SELKIES_APP_LOGS stays off: Stellarium prints thousands of
# lines on every start, and the "STELLARIUM IS READY" banner from
# svc-stellarium-ready has to stay the last block in `docker logs`.
ENV TITLE="Stellarium" \
    SELKIES_UI_TITLE="Stellarium" \
    SELKIES_ENABLE_BASIC_AUTH="false" \
    RESTART_APP="true" \
    SELKIES_SESSION_SWITCH="false"

# At the DPI Selkies hands a HiDPI browser, Stellarium scales its panels but
# draws the sky into a quarter of the window and leaves the rest black.
# Streaming every browser at its CSS size with the DPI fixed at 96 keeps the
# whole window drawn at one consistent size on any display. HiDPI can still be
# switched on per browser in the Selkies sidebar.
ENV SELKIES_USE_CSS_SCALING="true" \
    SELKIES_SCALING_DPI="96"

# The `stellarium` package pulls its own Qt dependency chain. On top of that:
#   * mesa DRI drivers (libgl1-mesa-dri) so the sky renders via llvmpipe when no
#     GPU is present (the base renders on the GPU when one is); Stellarium is a
#     real-time OpenGL app, so this software-GL fallback is what makes it work
#     on a GPU-less Unraid host,
#   * libglu1-mesa (GLU) + mesa-utils (glxinfo, used to sanity-check GL),
#   * fontconfig + Noto/DejaVu so star/constellation/UI labels render (missing
#     fonts show as blank boxes), incl. CJK for localized sky-culture names,
#     plus locales.
#
# The upgrade takes the fixes Debian and Docker have published since
# LinuxServer built the base. Its edits to package config files such as
# sudoers are kept.
#
# The base has en_US.UTF-8 without listing it in /etc/locale.gen. An update of
# the locales package rebuilds from that list and would delete it, which leaves
# Stellarium in the C locale.
RUN set -eux; \
    apt-get update; \
    DEBIAN_FRONTEND=noninteractive apt-get upgrade -y \
        -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold; \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        stellarium \
        libgl1-mesa-dri libglu1-mesa mesa-utils \
        fontconfig \
        fonts-noto fonts-noto-cjk fonts-noto-color-emoji \
        fonts-dejavu fonts-dejavu-core \
        locales coreutils sed; \
    sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen; \
    locale-gen; \
    fc-cache -f >/dev/null 2>&1 || true; \
    apt-get clean; \
    rm -rf /var/lib/apt/lists/*

COPY rootfs/ /

# Init-log banner: single source at .github/assets/banner-raw.txt (CR stripped
# so a Windows checkout can't break it). Also blank the base's own adduser
# branding banner so the log shows only our print-banner.sh block.
COPY .github/assets/banner-raw.txt /usr/local/share/banner-raw.txt
RUN tr -d '\r' < /usr/local/share/banner-raw.txt > /usr/local/share/banner.txt; \
    rm -f /usr/local/share/banner-raw.txt; \
    : > /etc/s6-overlay/s6-rc.d/init-adduser/branding 2>/dev/null || true

# CA/PWA icon shown in the Selkies web client tab + sidebar.
COPY .github/assets/icon.png /usr/share/selkies/www/icon.png

RUN chmod +x /usr/local/bin/print-banner.sh \
             /etc/s6-overlay/s6-rc.d/init-dpi/run \
             /etc/s6-overlay/s6-rc.d/init-stellarium/run \
             /etc/s6-overlay/s6-rc.d/svc-stellarium-ready/run \
             /defaults/autostart

EXPOSE 3001
VOLUME /config
