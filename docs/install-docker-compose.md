# Install with Docker Compose

Complete [Prepare](prepare.md) first. You need the `customer/` folder from this repository on the Docker host.

## 1. Create your settings file

In the `customer/` folder, make a copy that only you can read:

```sh
cp .env.example .env
chmod 600 .env
```

Fill in `.env`. Enter hostnames only, without `https://`.

| Setting | What to enter |
| --- | --- |
| `BROKER_HOST` | The broker address from Prime |
| `BROKER_TOKEN` | The connection token from Prime |
| `JIRA_HOST` | Your Jira hostname, such as `jira.example.com` |
| `CONFLUENCE_HOST` | Your Confluence hostname. On Atlassian Cloud, it's the same as Jira. |
| `GITHUB_API_HOST` | Your GitHub Enterprise Server hostname, or `api.github.com` |
| `GITHUB_CLONE_HOST` | Your GitHub Enterprise Server hostname, or `github.com` |

## 2. Choose what Prime can reach

Open `frpc.toml` and delete the whole `[[proxies]]` block of any system you don't want to connect. The broker can't reach a system that has no block.

GitHub has two blocks: `github-api` for the API and `github-clone` for Git clone traffic. Keep or delete them together.

## 3. Start the broker

```sh
docker compose up -d
```

## 4. Check the connection

```sh
docker compose logs
```

Look for these messages:

| Message | Meaning |
| --- | --- |
| `login to server success` | The broker reached Prime and your token was accepted. |
| `start proxy success`, once for each system | The route is open. This doesn't confirm that the system itself is reachable. |

To check that the host can reach a system, run this with your own hostname. Any HTTP status means it can.

```sh
curl -sS -o /dev/null -w '%{http_code}\n' https://jira.example.com
```

If something doesn't match, see [Troubleshooting](troubleshooting.md).

**Next:** [connect Jira and Confluence](connect-atlassian.md) or [connect GitHub](connect-github.md).
