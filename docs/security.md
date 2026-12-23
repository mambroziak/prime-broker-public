# Security

This page answers the questions security teams usually ask. Every setting it describes is in this repository, so you can check it yourself.

## Network access

| Question | Answer |
| --- | --- |
| Does the broker accept connections? | No. It has no listening ports. On Kubernetes, a network policy also refuses inbound traffic. |
| What does it connect to? | Your hub at Prime, and the systems in your settings, all on port 443. On Kubernetes, the network policy blocks every other outbound port except DNS. |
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
| Connection token | Your `.env` file, or a Kubernetes Secret mounted as a file, and your hub | Connecting a broker to your hub. It gives no access to your systems by itself. |
| Jira, Confluence and GitHub tokens | Prime | What you grant them. The broker doesn't store or need them. |

Give the Jira, Confluence and GitHub tokens only the access Prime needs, and set an expiry that fits your policy. The broker controls which systems Prime can reach. The tokens control what Prime can do there.

## Logs

| Log | What it records |
| --- | --- |
| Broker, on your side | Connections and errors. Not the content of requests. |
| Hub, at Prime | Each request, allowed or refused: time, source address, method, hostname, path and status. Not headers, tokens, content or anything after `?` in the address. |

## Container

- Runs as a non-root user, with a read-only file system, no Linux capabilities and no way to gain privileges
- Has limits on memory and, with Docker Compose, on the number of processes
- On Kubernetes, uses the default seccomp profile, and has its own service account with no token or permissions
- Stores nothing on disk
- Uses the official [frp](https://github.com/fatedier/frp) client image, pinned by digest so it can't change without a change to this repository. You can also [build a minimal image](../images/README.md) from source, without an operating system.

## CIS Benchmarks

The deployment files are aligned with the parts of the CIS Benchmarks that cover containers and workloads. This is our own assessment, not a certification. Tests in this repository check the settings marked **Tested** on running containers, for every change.

### Docker

From the CIS Docker Benchmark 1.6, sections 4 and 5. These apply to your broker and to the hub that Prime runs.

| Control | How it's met | Tested |
| --- | --- | --- |
| 4.1 Non-root user | Every long-running container uses user 65534 | Yes |
| 4.5 Content trust | Images are pinned by digest instead | No |
| 4.6, 5.27 Health checks | Set on every long-running container | Yes |
| 5.4, 5.5 Capabilities, privileged mode | All capabilities dropped, never privileged. The hub's web server keeps one, to open ports 80 and 443. | Yes |
| 5.11, 5.12, 5.29 Memory, CPU and process limits | Set on every long-running container | Yes |
| 5.13 Read-only file system | Set on every container | Yes |
| 5.16, 5.17, 5.21, 5.31 Host namespaces | None are shared | Yes |
| 5.22, 5.26 Seccomp, new privileges | Docker's default seccomp profile, and new privileges blocked | Yes |
| 5.32 Docker socket | Never mounted | Yes |

Three controls are handled differently on purpose:

| Control | What we do instead |
| --- | --- |
| 5.15 Stop restarting after five failures | The broker keeps restarting, so it comes back by itself after a long outage. |
| 5.8, 5.14 Privileged ports, specific host interface | Applies to the hub only. It's a public web service, so it opens ports 80 and 443 on every interface. The broker opens none. |
| Hub start-up step | A short-lived container without network access runs as root to prepare the certificate volume, then exits. |

### Kubernetes

From the CIS Kubernetes Benchmark 1.12, section 5.

| Control | How it's met | Tested |
| --- | --- | --- |
| 5.1.5, 5.1.6 Service accounts | Its own account, with no permissions and no token mounted | No |
| 5.2 Pod security | Meets the **restricted** Pod Security Standard, the strictest level | Yes |
| 5.3.2 Network policies | No inbound traffic. Outbound only for DNS and port 443. | Outbound |
| 5.4.1 Secrets as files | The token is mounted as a file, not an environment variable | Yes |
| 5.6.2, 5.6.3 Seccomp and security context | Set on the pod and container | Yes |
| 5.6.1, 5.6.4 Namespaces | The guide installs into its own namespace, `prime-broker` | No |

To have your cluster enforce the restricted standard, label the namespace:

```sh
kubectl label namespace prime-broker pod-security.kubernetes.io/enforce=restricted
```

### Your part

| Area | What to do |
| --- | --- |
| Docker host or cluster | Harden it to your own standard. The other benchmark sections cover this. |
| `.env` file | Make it readable only by its owner: `chmod 600 .env` |
| Network policies | Use a network plugin that enforces them (5.3.1) |
| Secrets | Restrict who can read the token secret (5.1.2). Encrypt secrets at rest, or sync them from your vault (5.4.2). |
| AppArmor or SELinux | Turn it on for the host (Docker 5.2, 5.3) |
| Updates | Install new versions when Prime tells you about them |

## Report a concern

Contact your Prime team straight away if you think a token has been exposed. Stop the broker first if you want to cut off access while it's investigated.
