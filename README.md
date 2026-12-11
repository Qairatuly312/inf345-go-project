# IsPrime API

## What it does

This service checks whether a given integer is a prime number.

## Endpoints

- `GET /` - greeting (from the `GREETING` setting)
- `GET /healthz` - health check
- `GET /prime?num=17` - is 17 prime?
- `GET /metrics` - Prometheus metrics: `http_requests_total` (counter) and `http_request_duration_seconds` (histogram)

## Run

```bash
./scripts/run.sh
```

Custom port:

```bash
PORT=9000 ./scripts/run.sh
```

Default port is 8080.

In Docker:

```bash
docker build -t isprime .
docker run --rm -e PORT=8080 -p 8080:8080 isprime
```

## Test

```bash
./scripts/test.sh
```

## How a change reaches the cluster

commit -> CI -> image -> Argo CD -> Pods -> dashboard

1. A pull request runs the tests (`.github/workflows/ci.yml`). A push to `main` runs them again, then builds the image for `linux/amd64` and `linux/arm64`, scans it with Trivy and publishes it to GHCR as `ghcr.io/qairatuly312/inf345-go-project:<commit SHA>`. The publish job has `needs: test` and `if: github.event_name == 'push'`: it never runs for a pull request, and on `main` it is skipped when the tests fail, so that commit gets no image.
2. Argo CD (`argocd/application.yaml`) follows the `k8s/` folder on `main`, with automated sync, prune and self-heal.
3. Kubernetes runs 2 Pods of the image named in `k8s/deployment.yaml`, behind the Service `isprime`.
4. Prometheus scrapes the Pods through the `prometheus.io/*` annotations on the Pod template; Grafana shows `dashboards/isprime.json`.

## Deploy

Once, on a new cluster:

```bash
kubectl create secret generic app-secret --from-literal=API_KEY=<value>
kubectl create namespace argocd
kubectl apply -n argocd --server-side -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.5.3/manifests/install.yaml
kubectl apply -f argocd/application.yaml
```

To deploy a new version:

1. Merge to `main` and wait for CI on `main` to be green (the image is now in GHCR).
2. Put that commit's full SHA in `k8s/deployment.yaml` (and `infra/variables.tf`):

   ```bash
   git switch main && git pull
   SHA=$(git rev-parse HEAD)
   git switch -c deploy-${SHA:0:7}
   sed -i '' "s|inf345-go-project:[0-9a-f]\{40\}|inf345-go-project:$SHA|" k8s/deployment.yaml infra/variables.tf
   git commit -am "deploy ${SHA:0:7}"
   git push -u origin HEAD
   ```

3. Merge that pull request. Argo CD rolls it out within three minutes:

   ```bash
   kubectl -n argocd get app isprime
   kubectl get pods -l app=isprime -w
   ```

## Rollback

Argo CD deploys what is on `main`, from `k8s/`. To roll back, undo the commit that deployed the bad version, with a new commit:

```bash
git log --oneline -- k8s/deployment.yaml
git revert <SHA of the bad deploy commit>
git push
```

Argo CD deploys the previous version within three minutes. Do not use `kubectl rollout undo`: self-heal would put the bad version back.

## Operate and inspect

Names and ports:

| What | Name | Port |
|---|---|---|
| Deployment, Pods | `isprime`, label `app=isprime`, 2 replicas | container `8080` (named `http`) |
| Service | `isprime` | `80` → `http` |
| ConfigMap | `isprime-config`: `PORT`, `GREETING` | |
| Secret | `app-secret`: `API_KEY` (never in Git) | |
| Argo CD app | `isprime` in namespace `argocd` | UI: `kubectl port-forward -n argocd svc/argocd-server 8443:443` → https://127.0.0.1:8443 |
| Probes | readiness and liveness: `GET /healthz` on `http` | readiness every 5 s, liveness every 10 s, 3 failures |

How the system reacts:

- Argo CD checks Git about every 3 minutes. To make it look now:
  `kubectl -n argocd annotate app isprime argocd.argoproj.io/refresh=hard --overwrite`
- Self-heal: anything changed or deleted by hand in the cluster (replicas, the Service, ...) is put back to what Git says within seconds. Git is the only lasting way to change the cluster.
- A rolling update removes old Pods only after new Pods are Ready. If new Pods never become Ready, the old ones keep serving and the app shows `Progressing`/`Degraded` in Argo CD.
- Readiness failing: the Pod stays Running but `0/1`, gets no traffic from the Service. Liveness failing: the container is restarted (`RESTARTS` goes up).
- The app reads the ConfigMap as environment variables only when a container starts. After a ConfigMap change has synced, existing Pods still have the old value until they are recreated: `kubectl delete pod -l app=isprime` (the Deployment starts new ones with the new value).
- Prometheus scrapes every 5 s and finds Pods by their annotations, so new Pods appear and deleted Pods disappear from Status → Target health on their own.

Commands:

```bash
kubectl -n argocd get app isprime                     # Synced/OutOfSync, Healthy/Progressing/Degraded
kubectl get deploy,rs,pods -l app=isprime             # replicas, ReplicaSets, READY, RESTARTS
kubectl get pods -l app=isprime -w                    # watch changes live
kubectl rollout status deploy/isprime
kubectl describe pod <pod>                            # Events at the bottom: probe failures, image pulls
kubectl get events --sort-by=.lastTimestamp | tail
kubectl logs deploy/isprime                           # JSON log line per request
kubectl get configmap isprime-config -o yaml
kubectl get deploy isprime -o jsonpath='{.spec.template.spec.containers[0].image}'
kubectl port-forward svc/isprime 8080:80              # then curl localhost:8080/
gh run list --limit 5                                 # CI runs; gh run view <id> --log-failed
```

Prometheus queries (http://localhost:9090 → Query):

```promql
up{job="app"}                                          # 1 per Pod that answered the last scrape
sum by (route) (rate(http_requests_total[1m]))         # requests per second
histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket[1m])))
```

Terraform: `terraform plan` compares `infra/*.tf` with the state and with Docker: `+` create, `~` change in place, `-/+` replace, `-` destroy. A variable can be changed for one run without editing a file: `terraform plan -var host_port=8081`. Port 8080 is taken while `kubectl port-forward svc/isprime 8080:80` runs.

## Monitoring

On a laptop, with Docker Compose (the app, Prometheus and Grafana):

```bash
docker compose -f monitoring/compose.yaml up -d --build
```

In the cluster:

```bash
kubectl apply -f monitoring/k8s/prometheus.yaml
kubectl create configmap grafana-dashboards -n monitoring --from-file=dashboards/
kubectl apply -f monitoring/k8s/grafana.yaml
kubectl port-forward -n monitoring svc/prometheus 9090:9090
kubectl port-forward -n monitoring svc/grafana 3000:3000
```

- Prometheus: http://localhost:9090 (Status → Target health)
- Grafana: http://localhost:3000 → Dashboards → IsPrime - RED: requests per second, share of 5xx, p95 latency, up

## Infrastructure

`infra/` runs the same image as a Docker container with Terraform:

```bash
cd infra
terraform init
terraform plan
terraform apply
terraform destroy
```

State (`*.tfstate`) and `.terraform/` are never committed; `.terraform.lock.hcl` is.
