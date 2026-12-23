# Troubleshooting

Start with the broker's log. [Check the connection](manage.md#check-the-connection) shows how to read it.

## The broker doesn't connect to Prime

| Log message | Likely cause and fix |
| --- | --- |
| `register control error` | The token doesn't match. Copy it again from what Prime sent you, with no spaces or quotes. |
| `failed to verify certificate` | A device between the broker and Prime is replacing the hub's certificate. Exempt your broker address from TLS inspection. |
| `connect to server error` with `no such host` | The broker address can't be looked up. Check its spelling, and that DNS works from the host or cluster. |
| `connect to server error` with `i/o timeout`, `no route to host` or `connection refused` | The firewall is blocking the connection. Allow outbound port 443 to your broker address. |
| `start error: new proxy [...] error` | Another broker is already connected to your hub. Stop the other one, or wait a minute if you just replaced it. |

## Prime gets an error from one system

The broker is connected, but requests to one system fail with **502 Bad Gateway**.

| Log message | Likely cause and fix |
| --- | --- |
| `connect to local service [...] error` with `no such host` | The system's hostname can't be looked up from the broker. Check its spelling and your internal DNS. |
| `connect to local service [...] error` with a timeout, `no route to host` or `connection refused` | The broker can't reach the system on port 443. Check the firewall between them. |
| No error in the log | Prime's hub may not accept the system's certificate. It must come from a public certificate authority and match the hostname you gave Prime. |

If a system isn't mentioned in the log at all, it isn't in your settings. See [Change which systems Prime can reach](manage.md#change-which-systems-prime-can-reach).

## In Prime

| What you see | Likely cause and fix |
| --- | --- |
| The integration card shows **Invalid** | The API token was revoked, expired or mistyped, or the Proxy URL is wrong. Check both on the integration's edit screen. For Jira and Confluence, also check that the token is a classic one, without scopes. |
| Jira projects are missing, or no tickets appear | The integration was saved without **Configure**, or the integration user can't see those projects. |
| A repository is missing from **Configure** | The token can't access it. Check **Repository access** on the fine-grained token. |
| Repositories are listed, but scans fail | Git clone traffic may not be set up. Check that the `github-clone` route is in your settings, then contact your Prime team. |
| Pull request findings aren't posted to GitHub | Comments aren't turned on in the pull request rule, or the token lacks **Read and write** on Pull requests and Commit statuses. |
| A Proxy URL shows **403** in your browser | This is expected. These addresses accept requests only from Prime. |

## On Kubernetes

| What you see | Likely cause and fix |
| --- | --- |
| The pod stays at `ContainerCreating`, and `kubectl describe pod` shows `FailedMount` for the volume `token` | The token secret is missing, or has the wrong name or key. [Create the token secret](install-kubernetes.md#create-the-token-secret). |
| The pod shows `Running` but `0/1` ready | The broker isn't connected to Prime. See [The broker doesn't connect to Prime](#the-broker-doesnt-connect-to-prime). |
| The pod shows `ImagePullBackOff` | The cluster can't download the image. Allow the registry addresses in [Firewall requirements](prepare.md#firewall-requirements), or use your own registry. If you use your own, check that `image.digest` matches the image there. |
| Every connection times out, but works from other pods | The network policy allows only DNS and port 443. Add any other port you need to `networkPolicy.egressPorts`. |
| `helm install` fails with a message about `values` | A setting is misspelled, or a hostname includes `https://`. The message names the setting. |

## Get help

Send your Prime team the broker's log and the time of the problem. The log includes your systems' hostnames, but not your token. Never send your `.env` file or token.
