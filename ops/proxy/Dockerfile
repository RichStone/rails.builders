# Rebuild the private shared proxy from the reviewed upstream release.
FROM golang:1.27.5 AS build
WORKDIR /app
ADD https://github.com/basecamp/kamal-proxy.git#ef6eb213914879a91f35be6e6c9153c287ea8d1c .
RUN go mod verify && go test ./... && make build VERSION=0.10.5

FROM richwhale/kamal-proxy@sha256:2b193530f7434006947e0ae9c3f2275665e104b1fd3329c306ddd20cbd131c38 AS previous
FROM basecamp/kamal-proxy@sha256:0e725e198234631118d2cce77db396da1d558638099cb116fb556da3e813260c

USER root
RUN apt-get update -qq &&     DEBIAN_FRONTEND=noninteractive apt-get upgrade -y &&     rm -rf /var/lib/apt/lists/*

COPY --from=previous /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=build /app/bin/kamal-proxy /usr/local/bin/kamal-proxy

USER kamal-proxy:kamal-proxy
LABEL org.opencontainers.image.source="https://github.com/RichStone/rad.looplabs.cc"     org.opencontainers.image.revision="ef6eb213914879a91f35be6e6c9153c287ea8d1c"     org.opencontainers.image.version="0.10.5.20261226"
