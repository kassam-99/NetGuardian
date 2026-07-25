# NetGuardian - production image
# Interactive scapy-based network security toolkit (entry point: NetGaurdian.py).
#
# This is a raw-packet tool: ARP/ICMP discovery, SYN/ACK/FIN/etc. scans, traffic
# sniffing, MAC spoofing and IP-forwarding toggling all require CAP_NET_RAW /
# CAP_NET_ADMIN and the host network. Docker here provides a reproducible
# dependency environment, NOT security isolation. Run with:
#   docker run --rm -it --net=host --cap-add=NET_RAW --cap-add=NET_ADMIN netguardian
#
# The container runs as root on purpose: raw sockets and MAC/sysctl changes need
# the added capabilities to be in the effective set, which only holds for uid 0
# (or with ambient caps). A non-root user would silently break every scapy
# feature, so we do not add one here.

# ---- Stage 1: build Python deps (needs a compiler for netifaces) ----
FROM python:3.12-slim AS builder

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

RUN apt-get update && apt-get install -y --no-install-recommends \
        gcc \
        python3-dev \
        libpcap-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY requirements.txt .
# Install into an isolated prefix we can copy into the runtime stage.
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ---- Stage 2: runtime ----
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    MPLBACKEND=Agg

# Runtime system deps the tool shells out to / links against:
#   libpcap0.8    - packet capture backing scapy
#   tcpdump       - used by scapy for sniffing on some paths
#   iproute2      - `ip`
#   iputils-ping  - `ping`
#   net-tools     - `ifconfig` (MAC-address change path)
#   procps        - `sysctl` (IP-forwarding toggle)
#   curl          - public-IP lookup (`curl ifconfig.me`)
#   sudo          - the MAC-change path invokes `sudo ifconfig ...`
# (`timeout` is provided by coreutils in the base image.)
RUN apt-get update && apt-get install -y --no-install-recommends \
        libpcap0.8 \
        tcpdump \
        iproute2 \
        iputils-ping \
        net-tools \
        procps \
        curl \
        sudo \
    && rm -rf /var/lib/apt/lists/*

# Bring in the pre-built Python packages from the builder stage.
COPY --from=builder /install /usr/local

WORKDIR /app
COPY . .

ENTRYPOINT ["python3", "NetGaurdian.py"]
