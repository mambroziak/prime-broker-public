# Manage the broker

Run Docker Compose commands in the `customer/` folder, and Kubernetes commands from the root of this repository.

## Check the connection

| Platform | Command |
| --- | --- |
| Docker Compose | `docker compose logs --tail 50` |
| Kubernetes | `kubectl -n prime-broker logs deployment/prime-broker --tail 50` |

For a quick check, `docker compose ps` shows `healthy`, and `kubectl -n prime-broker get pods` shows `1/1`, while the broker has an open connection. The log has the detail.

A connected broker's most recent messages include `login to server success` and `start proxy success`. The broker reconnects by itself after a network interruption, so earlier connection errors don't matter if these follow them.

## Change which systems Prime can reach

| Platform | What to do |
| --- | --- |
| Docker Compose | Add or delete `[[proxies]]` blocks in `frpc.toml`, then run `docker compose restart` |
| Helm or Terraform | Change `systems` in `my-values.yaml`, then upgrade as shown under [Upgrade](#upgrade) |
| Plain manifest | Edit `broker.yaml` and apply it again, then run `kubectl -n prime-broker rollout restart deployment/prime-broker` |

If you change a system's hostname, tell your Prime team. The same hostname is set on your hub.

## Replace the token

Ask your Prime team for a new token. The old one stops working when Prime switches your hub to the new one, so agree a time.

**Docker Compose:** change `BROKER_TOKEN` in `.env`, then run `docker compose up -d`.

**Kubernetes:** put the new token in `broker-token.env` as you did at installation, then run:

```sh
kubectl -n prime-broker create secret generic prime-broker-token --from-env-file=broker-token.env \
  --dry-run=client -o yaml | kubectl apply -f -
rm broker-token.env
kubectl -n prime-broker rollout restart deployment/prime-broker
```

## Upgrade

Get the new version of this repository and keep your own settings files. Then run:

| Platform | Command |
| --- | --- |
| Docker Compose | `docker compose up -d` |
| Helm | `helm upgrade prime-broker ./customer/helm --namespace prime-broker --values my-values.yaml` |
| Terraform | `terraform apply` |
| Plain manifest | Enter your hostnames in the new `broker.yaml`, then apply it |

Prime can't reach your systems for a few seconds while the broker restarts.

## Stop or remove the broker

Stopping the broker ends all access through it immediately.

| Platform | Stop | Remove |
| --- | --- | --- |
| Docker Compose | `docker compose stop` | `docker compose down`, then delete the folder |
| Helm | `kubectl -n prime-broker scale deployment/prime-broker --replicas=0` | `helm uninstall prime-broker -n prime-broker`, then `kubectl delete namespace prime-broker` |
| Terraform | Same as Helm | `terraform destroy`, then `kubectl delete namespace prime-broker` |
| Plain manifest | Same as Helm | `kubectl delete namespace prime-broker` |

When you remove the broker for good, also revoke the Jira, Confluence and GitHub tokens you created for Prime, and tell your Prime team so they can shut down your hub.
