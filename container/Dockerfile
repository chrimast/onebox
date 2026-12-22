FROM debian:12-slim
RUN apt-get update && apt-get install -y --no-install-recommends bash ca-certificates curl wget jq openssl tar gzip python3 && rm -rf /var/lib/apt/lists/*
WORKDIR /opt/onebox
COPY install.sh .
ARG TARGETARCH
ARG SB_VERSION
RUN bash -c 'source ./install.sh && SB_ARCH=$TARGETARCH && PACKAGE_MANAGER=apt-get && ver=${SB_VERSION:-$(get_latest_version)} && install_kernel "$ver" preserve'  && chmod 755 /usr/local/lib/onebox /usr/local/lib/onebox/sing-box && install -d -o 65532 -g 65532 -m 700 /etc/onebox
COPY container/start.sh container/http.py ./
USER 65532:65532
ENTRYPOINT ["bash", "./start.sh"]
