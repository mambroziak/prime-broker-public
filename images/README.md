# Minimal images

Builds the broker (`frpc`) and the hub (`frps`) from the unmodified source of [frp](https://github.com/fatedier/frp), on an empty base image. The images have no operating system, shell or package manager, so there is less to patch and less for an attacker to use.

The deployment files use the official frp images. These aren't published yet, but you can build them yourself.

## What's inside

| File | Purpose |
| --- | --- |
| `/usr/bin/frpc` or `/usr/bin/frps` | The program, without frp's web dashboard |
| `/usr/bin/check` | Health and network checks. Its source is in `check/`. |
| `/etc/ssl/certs/ca-certificates.crt` | Public certificate authorities, in `frpc` only |
| `/licenses/frp/LICENSE` | frp's license |

The build uses a fixed frp commit and a fixed Go image. Both programs run as user 65534.

## Build

You need Docker. Run this from the root of the repository:

```sh
docker build --target frpc -t prime-broker/frpc:dev images
docker build --target frps -t prime-broker/frps:dev images
```

To check the programs against the Go vulnerability database, run this. It fails if it finds a known vulnerability that the programs can reach.

```sh
docker build --target scan --no-cache-filter scan images
```

New vulnerabilities are found all the time, so a clean result is only true on the day of the build. This repository's CI builds and scans the images again every week.

## Use with Helm

Push `frpc` to your own registry, then add this to `my-values.yaml`:

```yaml
image:
  repository: registry.example.com/prime-broker/frpc
  tag: dev
  digest: ""   # or your image's digest
readinessCommand: [/usr/bin/check, connected]
```

## Check the network

The image has no shell, so use `check` to test whether the broker can reach a system. `open` means it can.

```sh
kubectl -n prime-broker exec deployment/prime-broker -- check reach jira.example.com:443
```
