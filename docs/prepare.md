# Prepare

Have these ready before you install. Each row can go to a different person, and none of it needs a Prime account except the last.

## Checklist

| Area | What to have ready | Owner |
| --- | --- | --- |
| Broker host | A host with Docker and Docker Compose, or a Kubernetes cluster. It must reach each system you connect on port 443. | Platform team |
| Network | The outbound access listed under [Firewall requirements](#firewall-requirements). | Network team |
| Hostnames | The internal hostname of each system you connect. | System administrators |
| From Prime | Your broker address, connection token, `{customer}` identifier and `{domain}`. | Prime team |
| Atlassian | An integration user and API token. See [Connect Jira and Confluence](connect-atlassian.md). | Atlassian administrator |
| GitHub | A fine-grained personal access token. See [Connect GitHub](connect-github.md). | GitHub administrator |
| Prime | One or two Prime Admins. Only Admins can connect integrations. | Project lead |

Prime sends the connection token through a secure channel. Keep every token in your password manager or secrets vault, and don't send tokens by email, chat or ticket.

## Firewall requirements

The broker only makes outbound connections, so you don't need any inbound rules. Allow these from the broker host or your cluster:

| Destination | Port | Needed for |
| --- | --- | --- |
| Your broker address, `broker-{customer}.{domain}` | 443, TCP | The connection to Prime |
| Each system you connect | 443, TCP | Forwarding Prime's requests |
| `ghcr.io` and `pkg-containers.githubusercontent.com` | 443, TCP | Downloading the container image. Not needed if you use your own registry. |
| Your DNS server | 53, UDP and TCP | Looking up the hostnames above |

Two things to check with your network team:

- **TLS inspection.** The broker verifies the hub's certificate and refuses to connect if a device replaces it. Exempt your broker address from inspection.
- **WebSockets.** The connection is a long-lived WebSocket. Your firewall must allow WebSockets to your broker address.

If outbound traffic must go through an HTTP proxy, talk to your Prime team before you install.

## Resources

The broker uses about 10 MB of memory when idle. Its limit is 256 MiB on Docker Compose and Kubernetes. The Helm chart requests 50m CPU and 64 MiB. It stores no data, so it needs no disk volume or backup.

**Next:** install on [Docker Compose](install-docker-compose.md) or [Kubernetes](install-kubernetes.md).
