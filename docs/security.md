# Security

This page answers the questions security teams usually ask. Every setting it describes is in this repository, so you can check it yourself.

## Network access

| Question | Answer |
| --- | --- |
| Does the broker accept connections? | No. It has no listening ports, and the Helm chart and manifest also include a policy that refuses inbound traffic. |
| What does it connect to? | Your hub at Prime, and the systems in your settings, all on port 443. |
| Who decides which systems are reachable? | You do. The list is in `frpc.toml` or your Helm values, on your side. The hub can't ask the broker to connect to anything else. |
| How do you cut off access? | Stop the broker. Access through it ends immediately. |
| Is anything shared with other customers? | No. You have your own hub, addresses and token. |

## Encryption and trust

| Connection | Protection |
| --- | --- |
| Broker to hub | Secure WebSocket (TLS). The broker verifies the hub's certificate and won't connect if the check fails. |
| Hub to your system, through the broker | A separate HTTPS connection inside the tunnel. The hub verifies your system's certificate and hostname. The broker can't read this traffic. |
| Prime to hub | HTTPS. The hub refuses requests that don't come from Prime's own address. |

**What Prime can see:** your hub is where HTTPS from Prime ends and HTTPS to your system begins, so it handles requests and responses unencrypted in memory. These include the API tokens you give Prime for each system. This is the same data Prime handles in any integration without a broker.

## Credentials

| Credential | Where it's kept | What it allows |
| --- | --- | --- |
| Connection token | Your `.env` file or Kubernetes Secret, and your hub | Connecting a broker to your hub. It gives no access to your systems by itself. |
| Jira, Confluence and GitHub tokens | Prime | What you grant them. The broker doesn't store or need them. |

Give the Jira, Confluence and GitHub tokens only the access Prime needs, and set an expiry that fits your policy. The broker controls which systems Prime can reach. The tokens control what Prime can do there.

## Container

- Runs as a non-root user, with a read-only file system, no Linux capabilities and no way to gain privileges
- On Kubernetes, uses the default seccomp profile, and has no service account token or cluster permissions
- Stores nothing on disk. Its log records connections and errors, not the content of requests.
- Uses the official [frp](https://github.com/fatedier/frp) client image at a fixed version

## Report a concern

Contact your Prime team straight away if you think a token has been exposed. Stop the broker first if you want to cut off access while it's investigated.
