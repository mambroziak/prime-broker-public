# The broker (frpc) and hub (frps), built from frp's unmodified source on an empty base image: no operating
# system, shell or package manager. Targets: frpc, frps, and scan, which fails on a known vulnerability.
FROM --platform=$BUILDPLATFORM golang:1.27.5-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS build
ARG FRP_VERSION=v0.72.1
ARG FRP_COMMIT=e5b06c767f624883bfde83313ff244100d73630b
ARG TARGETOS TARGETARCH
RUN apk add --no-cache git ca-certificates
RUN git clone -q --depth 1 --branch "$FRP_VERSION" https://github.com/fatedier/frp /src/frp \
 && test "$(git -C /src/frp rev-parse HEAD)" = "$FRP_COMMIT"
COPY check /src/check
ENV CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH GOFLAGS="-trimpath -mod=readonly"
# noweb leaves out frp's web dashboards, which we don't use. timetzdata makes the TZ setting work.
RUN cd /src/frp \
 && go build -ldflags "-s -w" -tags frpc,noweb,timetzdata -o /out/frpc ./cmd/frpc \
 && go build -ldflags "-s -w" -tags frps,noweb,timetzdata -o /out/frps ./cmd/frps \
 && cd /src/check && go vet . && GOOS= GOARCH= go test . \
 && go build -ldflags "-s -w" -o /out/check .

FROM --platform=$BUILDPLATFORM build AS scan
RUN GOOS= GOARCH= GOBIN=/usr/local/bin go install golang.org/x/vuln/cmd/govulncheck@v1.11.0
RUN for program in frpc frps check; do echo "$program"; govulncheck -mode=binary "/out/$program" || exit 1; done

FROM scratch AS base
COPY --from=build /src/frp/LICENSE /licenses/frp/LICENSE
COPY --from=build /out/check /usr/bin/check
USER 65534:65534

FROM base AS frps
COPY --from=build /out/frps /usr/bin/frps
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s CMD ["/usr/bin/check", "listening", "7000"]
ENTRYPOINT ["/usr/bin/frps"]

FROM base AS frpc
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=build /out/frpc /usr/bin/frpc
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s CMD ["/usr/bin/check", "connected"]
ENTRYPOINT ["/usr/bin/frpc"]
