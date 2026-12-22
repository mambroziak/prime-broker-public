# Prime Broker

**Connect Jira, Confluence and GitHub inside your network to Prime, with no inbound firewall rules.**

Prime Broker is one small container that you run in your network. It opens an outbound connection to Prime on port 443, and Prime reaches the systems you choose through that connection. You decide which systems those are, and stopping the container ends all access through it.

| | |
| --- | --- |
| **No inbound access** | The broker opens no listening ports. You don't need inbound rules, a VPN or a public address. |
| **You choose what's reachable** | The broker connects only to the systems listed in a file you hold. Prime can't add to that list. |
| **No other vendors in the path** | Traffic runs between your network and Prime. No third-party account is needed. |
| **Encrypted all the way** | Requests travel as HTTPS from Prime's hub to your system, inside a tunnel that is itself encrypted. |
| **Runs where you do** | Docker Compose, Kubernetes, Helm or Terraform. |

## How it works

```mermaid
flowchart LR
  subgraph prime [Prime]
    app[Prime application] -->|HTTPS| hub[Your dedicated hub]
  end
  subgraph network [Your network]
    broker[Prime Broker] -->|HTTPS| jira[Jira]
    broker -->|HTTPS| confluence[Confluence]
    broker -->|HTTPS| github[GitHub]
  end
  broker ==>|Outbound secure WebSocket, port 443| hub
```

1. The broker connects out to your hub at Prime, checks the hub's certificate and signs in with your token.
2. Prime sends a request for one of your systems to that system's address on your hub.
3. The hub passes the request through the open connection. The broker forwards it to the system you configured.

## Get started

| Step | Guide | Who it's for |
| --- | --- | --- |
| 1 | [Prepare](docs/prepare.md): what to have ready, and firewall requirements | Project lead, network team |
| 2 | Install on [Docker Compose](docs/install-docker-compose.md) or [Kubernetes, Helm or Terraform](docs/install-kubernetes.md) | Platform team |
| 3 | [Connect Jira and Confluence](docs/connect-atlassian.md) | Atlassian administrator |
| 4 | [Connect GitHub](docs/connect-github.md) | GitHub administrator |

Afterwards:

- [Manage the broker](docs/manage.md): check it, change what's reachable, replace the token, upgrade or remove it
- [Troubleshooting](docs/troubleshooting.md): symptoms, log messages and fixes
- [Security](docs/security.md): for your security review

## Compatibility

| System | Status |
| --- | --- |
| Jira Cloud and Confluence Cloud | API access through the broker verified |
| GitHub.com | API access and `git clone` through the broker verified |
| Jira Data Center, Confluence Data Center, GitHub Enterprise Server | Not yet verified. Confirm your versions with your Prime team before you install. |

| Platform | Status |
| --- | --- |
| Docker Compose | Verified |
| Kubernetes, with Helm 3, Helm 4 or plain manifests | Verified on Kubernetes 1.37 |
| Terraform, with the Helm provider 3.x | Verified |

### Current limits

- Each system must be reachable on port 443, with a certificate from a public certificate authority. Private certificate authorities aren't supported yet.
- The broker carries requests only to the systems you list. Content that a system serves from another address doesn't go through it, such as Jira Cloud attachments (`api.media.atlassian.com`) and GitHub source archives (`codeload.github.com`).
- Jira and Confluence connect with classic API tokens. API tokens with scopes aren't supported through the broker.
- Run one broker for each hub. A second one can't take over the same systems while the first is connected.

## What's in this repository

| Folder | Contents |
| --- | --- |
| [`customer/`](customer/) | Everything you deploy: the Docker Compose file, Helm chart and Kubernetes manifest |
| [`docs/`](docs/) | The guides linked above |
| [`prime/`](prime/) | The hub, which Prime runs for you. Included so you can review it. |
| [`test/`](test/) | Automated tests of the broker and hub together |

Prime Broker is built on [frp](https://github.com/fatedier/frp) and [Caddy](https://github.com/caddyserver/caddy), both open source under the Apache 2.0 license.

## Get help

Contact your Prime team. Include the broker's log, but never your token or `.env` file.
