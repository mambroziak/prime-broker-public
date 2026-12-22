# Prime hub

The hub is the Prime end of the connection. Prime runs one for each customer, so each has its own token and addresses. **You don't need to install anything from this folder.** It's here so you can see how the other end works.

## How it works

1. Your broker connects to the hub at `broker-{customer}.{domain}` and proves itself with your token.
2. When Prime needs one of your systems, it sends the request to that system's address on the hub, such as `jira-{customer}.{domain}`.
3. The hub accepts the request only if it comes from Prime's own network address. It refuses all others.
4. The hub sends the request through your broker's connection to the system, using HTTPS and checking the system's certificate.

Only the web server, Caddy, is reachable from the internet. The tunnel service behind it, frps, publishes no ports.

## Set up a hub

1. Point these DNS names at the host: `broker-`, `jira-`, `wiki-`, `git-` and `git-clone-`, each followed by `{customer}.{domain}`. `git-clone-` carries Git clone traffic.
2. Open ports 80 and 443. Caddy also uses them to get its certificates.
3. Copy `.env.example` to `.env` and fill it in. Generate a new token for each customer with `openssl rand -hex 32`. The system hostnames must match the ones in the customer's `.env`.
4. Run `docker compose up -d`.

`PRIME_SOURCE_CIDR` is the address the hub accepts requests from, as Caddy sees it. Behind a load balancer, Caddy sees the load balancer's address instead, so the check in `Caddyfile` must be adapted first.
