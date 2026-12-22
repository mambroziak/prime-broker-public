# Prime Broker deployment files

Everything you need to run the broker. Each guide starts from these files.

| Path | Use it with | Guide |
| --- | --- | --- |
| `docker-compose.yml`, `.env.example`, `frpc.toml` | Docker Compose | [Install with Docker Compose](../docs/install-docker-compose.md) |
| `helm/` | Helm or Terraform | [Install on Kubernetes](../docs/install-kubernetes.md) |
| `kubernetes/broker.yaml` | `kubectl`, without Helm | [Install with a plain manifest](../docs/install-kubernetes.md#install-with-a-plain-manifest) |

Start with [Prepare](../docs/prepare.md) for what to have ready and the firewall requirements.
