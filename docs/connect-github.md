# Connect GitHub

Connect GitHub so Prime scans the repositories you choose and reviews pull requests.

Use a fine-grained personal access token. The Prime GitHub App has no proxy setting, so it doesn't work through a broker.

> **Before you start:** GitHub uses two routes, one for the API and one for Git clone traffic. Confirm the Git clone setup with your Prime team before you connect, because repository scans depend on it.

## Create a fine-grained token

You can do this before the broker is installed.

1. In GitHub, go to **Settings › Developer settings › Personal access tokens › Fine-grained tokens** and click **Generate new token**.
2. Enter a name and expiry, and set **Resource owner** to your organization.
3. Under **Repository access**, select **All repositories**, or only those in scope. You choose which ones Prime analyzes later, in Prime.
4. Under **Repository permissions**, set the access levels in the table below.
5. Under **Organization permissions**, set **Issue types** to **Read-only**. Prime uses it to set the type of issues it creates.
6. Click **Generate token**, copy the value and store it in your secrets vault. GitHub doesn't show it again.

If your organization requires approval for fine-grained tokens, an organization owner needs to approve it.

| Repository permission | Access | What Prime uses it for |
| --- | --- | --- |
| Contents | Read-only | Reading code for scans and reviews |
| Issues | Read and write | Reading issues, and creating tickets from Prime |
| Pull requests | Read and write | Reading pull requests and posting review comments |
| Projects | Read and write | Adding tickets Prime creates to GitHub Projects |
| Commit statuses | Read and write | Posting the Prime check that can block a merge |
| Webhooks | Read and write | Registering the webhook that starts automatic reviews |

GitHub adds **Metadata: Read-only** by itself. If you'd rather start with a read-only token, agree the permissions with your Prime team first. Prime then can't comment on pull requests or report its check.

## Connect in Prime

You need to be a Prime Admin, and the broker must be [connected](manage.md#check-the-connection).

1. Go to **Settings › Integrations**, click **Add Integration**, then select **GitHub** and **GitHub Token**.
2. Fill in **Source Name**, **GitHub Org Name** and **GitHub Token**.
3. For GitHub Enterprise Server, switch on **Self Hosted** and enter your **GitHub Server URL**.
4. Tick **Proxy** and enter `https://git-{customer}.{domain}` as the **Proxy URL**.
5. Click **Configure**, choose the repositories, then click **Save**.

### Field reference

| Field | Required | What to enter |
| --- | --- | --- |
| Source Name | Yes | A label for this connection |
| GitHub Org Name | Yes | The organization the token belongs to. An organization that's already connected can't be added again. |
| GitHub Token | Yes | The fine-grained token. It's hidden after you save. |
| Self Hosted | GitHub Enterprise Server only | Switch on to enter your server's URL |
| GitHub Server URL | With Self Hosted | Your server's API URL, starting with `https://` |
| Proxy | Yes | Tick to connect through the broker |
| Proxy URL | Yes | `https://git-{customer}.{domain}` |

## Turn on pull request reviews

Prime reads code and posts results through the broker, but a review starts from your side. Either a webhook from GitHub or a trigger link called by your CI tells Prime about the pull request. With GitHub Enterprise Server, both need outbound HTTPS from your network to Prime. They don't go through the broker.

1. In Prime, go to **Settings › Code › Repository Scanning**.
2. Open the repository's **Settings** and click **Manage** next to **Pull request access**.
3. Install the webhook automatically, add it by hand with the URL and secret Prime shows, or generate a trigger link for your CI.

Installing it automatically needs **Webhooks: Read and write** on the token.

## Check the result

- The integration card on **Settings › Integrations** doesn't show **Invalid**.
- **Configure** lists your repositories.
- A first scan of a repository completes. This confirms that Git clone traffic works too.

If not, see [Troubleshooting](troubleshooting.md#in-prime).
