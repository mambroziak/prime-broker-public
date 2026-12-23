# Install on Kubernetes

Complete [Prepare](prepare.md) first. Choose one way to install:

- [Helm](#install-with-helm), recommended
- [Terraform](#install-with-terraform), which uses the same Helm chart
- [Plain manifest](#install-with-a-plain-manifest), if you don't use Helm

All three need the token secret below. Run the commands from the root of this repository.

## Create the token secret

The token stays in a Kubernetes Secret that you create, so it never appears in Helm values or Terraform state.

1. Create a file named `broker-token.env` with one line, using the connection token from Prime:

   ```
   BROKER_TOKEN=your-token
   ```

2. Create the namespace and the secret, then delete the file:

   ```sh
   kubectl create namespace prime-broker
   kubectl -n prime-broker create secret generic prime-broker-token --from-env-file=broker-token.env
   rm broker-token.env
   ```

If you sync secrets from a vault, have it create a secret with the same name and the key `BROKER_TOKEN`.

## Install with Helm

1. Create `my-values.yaml`. Enter hostnames only, without `https://`, and leave out any system Prime shouldn't reach.

   ```yaml
   brokerHost: broker-acme.example.com
   systems:
     jira: jira.example.com
     confluence: wiki.example.com
     githubApi: github.example.com     # api.github.com for GitHub.com
     githubClone: github.example.com   # github.com for GitHub.com
   ```

2. Install the chart:

   ```sh
   helm install prime-broker ./customer/helm --namespace prime-broker --values my-values.yaml
   ```

3. [Check the connection](#check-the-connection).

### Chart settings

| Setting | Default | Description |
| --- | --- | --- |
| `brokerHost` | None, required | The broker address from Prime |
| `systems.jira`, `systems.confluence`, `systems.githubApi`, `systems.githubClone` | Empty | Hostname of each system. The broker can't reach a system that is empty. Set at least one. |
| `tokenSecret.name` | `prime-broker-token` | The secret that holds the token |
| `tokenSecret.key` | `BROKER_TOKEN` | The key in that secret |
| `image.repository`, `image.tag` | `ghcr.io/fatedier/frpc`, the chart's version | Change these to use your own registry |
| `image.digest` | The digest of that version | Pins the exact image. If you change the tag, or your registry gives the image another digest, set the new one or `""`. |
| `networkPolicy.egressPorts` | `[443]` | TCP ports the broker may connect to, besides DNS |
| `imagePullSecrets` | `[]` | Credentials for a private registry |
| `readinessCommand` | A check for an open connection | Change it only for an image without `grep`, such as the [minimal image](../images/README.md) |
| `resources` | 50m CPU and 64 MiB requested, 256 MiB limit | Container resources |
| `podSecurityContext` | Non-root user 65534 | On OpenShift, set `runAsUser` and `runAsGroup` to `null` |
| `nodeSelector`, `tolerations`, `affinity` | Empty | Where the pod runs |
| `extraEnv`, `extraVolumes`, `extraVolumeMounts` | `[]` | Additions to the container |

## Install with Terraform

Create the namespace and token secret as above, then install the chart with the [Helm provider](https://registry.terraform.io/providers/hashicorp/helm/latest). It uses the same `my-values.yaml` as Helm.

```hcl
terraform {
  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
  }
}

provider "helm" {
  kubernetes = {
    config_path = "~/.kube/config"
  }
}

resource "helm_release" "prime_broker" {
  name      = "prime-broker"
  namespace = "prime-broker"
  chart     = "${path.module}/customer/helm"
  values    = [file("${path.module}/my-values.yaml")]
}
```

Set `chart` to the path of the `customer/helm` folder. Don't manage the token secret in the same configuration, because Terraform can store secret values in its state.

## Install with a plain manifest

1. Open `customer/kubernetes/broker.yaml` and follow the steps at the top of the file to enter your hostnames and remove any system Prime shouldn't reach.

2. Apply it:

   ```sh
   kubectl -n prime-broker apply -f customer/kubernetes/broker.yaml
   ```

3. Check the connection.

## Check the connection

```sh
kubectl -n prime-broker logs deployment/prime-broker
```

Look for these messages:

| Message | Meaning |
| --- | --- |
| `login to server success` | The broker reached Prime and your token was accepted. |
| `start proxy success`, once for each system | The route is open. This doesn't confirm that the system itself is reachable. |

`kubectl -n prime-broker get pods` shows `1/1` under `READY` while the broker has an open connection. If it shows `Running` but `0/1`, the broker has started but isn't connected.

To check that the broker can reach a system, run this with your own hostname. `open` means it can.

```sh
kubectl -n prime-broker exec deployment/prime-broker -- nc -zv -w 5 jira.example.com 443
```

If something doesn't match, see [Troubleshooting](troubleshooting.md).

## What gets installed

| Resource | Purpose |
| --- | --- |
| Deployment | One broker pod. It stays at one replica, because a hub accepts one broker at a time. |
| ConfigMap | The broker's settings, including the only systems it can reach |
| ServiceAccount | The pod's own account, with no permissions and no token |
| NetworkPolicy | Refuses all inbound traffic to the pod, and all outbound traffic except DNS and port 443. Your cluster's network plugin must support network policies for it to take effect. |

The broker needs no Kubernetes permissions. [Security](security.md#cis-benchmarks) lists how it lines up with the CIS Benchmarks.

**Next:** [connect Jira and Confluence](connect-atlassian.md) or [connect GitHub](connect-github.md).
