# Connect Jira and Confluence

Connect Jira so Prime sees planned work before it's built, and Confluence so Prime reads the design pages behind that work.

## Choose an integration type

Prime offers three types under **Source**. Which one to use depends on where your systems run.

| Source | What it connects | Use it for | Proxy URL |
| --- | --- | --- | --- |
| **Atlassian** | Jira and Confluence together, with one token | Atlassian Cloud | `https://jira-{customer}.{domain}` |
| **Jira** | Jira only | Self-managed Jira, or Jira Cloud on its own | `https://jira-{customer}.{domain}` |
| **Confluence** | Confluence only | Self-managed Confluence, or Confluence Cloud on its own | `https://wiki-{customer}.{domain}` |

- **On Atlassian Cloud**, Jira and Confluence share one hostname, so the single **Atlassian** integration covers both. This also means that a broker route to either product can reach both. To limit Prime to one of them, limit what the integration user can access.
- **For self-managed systems**, use **Jira** and **Confluence** as two separate integrations. Each system has its own address, and an integration takes only one Proxy URL.

### Supported tokens

| Token | Atlassian | Jira | Confluence |
| --- | --- | --- | --- |
| Classic API token, without scopes | Supported | Supported | Supported |
| API token with scopes | Not available in Prime | Not supported through the broker | Not supported through the broker |

Use a classic API token. Tokens with scopes use a different Atlassian address, `api.atlassian.com`, which the broker doesn't route. If your policy requires tokens with scopes, talk to your Prime team before you install.

## Prepare in Jira and Confluence

You can do this before the broker is installed.

1. **Choose an integration user.** A dedicated account is easiest to manage. A classic token can do whatever its user can, so give the user access only to the Jira projects and Confluence spaces Prime should read.
2. **Create a classic API token** for that user and store it in your secrets vault. On Atlassian Cloud, go to [API tokens](https://id.atlassian.com/manage-profile/security/api-tokens) and choose **Create API token**, not **Create API token with scopes**. For a self-managed system, confirm the token type for your version with your Prime team.
3. **List the Jira projects** Prime should read, and choose how far back the first fetch goes: 30, 60 or 90 days. If you select no projects, Prime reads every project the integration user can see.
4. **Note the details** you'll enter in Prime: the URL of each system and the integration user's email address.

## Connect in Prime

You need to be a Prime Admin, and the broker must be [connected](manage.md#check-the-connection).

1. Go to **Settings › Integrations**, click **Add Integration** and select **Atlassian**.
2. In **Source**, choose **Atlassian**, **Jira** or **Confluence**, as decided above.
3. Fill in **Name**, **URL**, **Email** and **API Token**. Leave **Scope Token** unticked.
4. For a self-managed system, tick **On Prem**.
5. Tick **Proxy** and enter the **Proxy URL** for your Source from the first table.
6. For **Atlassian** or **Jira**, click **Configure** and select the projects and the fetch window.
7. Click **Save**.
8. If you use separate integrations, repeat these steps for the other product.

If you save **Atlassian** or **Jira** without **Configure**, Prime stores the connection but doesn't start fetching.

### Field reference

| Field | Required | What to enter |
| --- | --- | --- |
| Source | Yes | Atlassian, Jira or Confluence |
| Name | Yes | A label for this connection, at least 3 characters |
| URL | Yes | Your own Atlassian, Jira or Confluence URL, starting with `https://`. Don't enter the Proxy URL here. |
| Email | Yes | The integration user's email address |
| API Token | Yes | The classic API token. It's hidden after you save. When you edit, leave it blank to keep the stored token. |
| Scope Token | No | Leave unticked. Shown for Jira and Confluence only. |
| On Prem | Self-managed only | Tick for a self-managed system. Shown for Jira and Confluence only. |
| Proxy | Yes | Tick to connect through the broker |
| Proxy URL | Yes | The address for your Source, from [Choose an integration type](#choose-an-integration-type) |

## Check the result

- No Atlassian integration card on **Settings › Integrations** shows **Invalid**.
- For Atlassian and Jira, **Configure** lists your Jira projects.
- After the first fetch, tickets appear in **Design › Tickets**. Use **Fetch** on the card to sync again.

If not, see [Troubleshooting](troubleshooting.md#in-prime).
