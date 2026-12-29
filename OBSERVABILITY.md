# Observability & Pod Isolation

- `observability_demo.sh` – starts Prometheus, Grafana, Falcosidekick UI, and the pod isolator, triggers a demo `CRITICAL` alert, and opens Grafana.
- `isolator.py` – webhook that labels pods (`security.falco.org/quarantined=true`) and creates a deny-all `NetworkPolicy` on `CRITICAL+` alerts.

## Start

Start Minikube with Calico (needed so `NetworkPolicy` actually blocks traffic):

```bash
minikube start -p minikube --driver=docker --cni=calico
```

Run the demo:

```bash
chmod +x ./observability_demo.sh
./observability_demo.sh
```

## UIs

- **Grafana:** `http://localhost:3000/d/falco-poc` (opens automatically, admin: `admin` / `admin`)
- **Falcosidekick UI:** `http://localhost:2802` (`admin` / `admin`)

## Cleanup

Stop port-forwards with `Ctrl+C`, then:

```bash
./observability_demo.sh --cleanup
```
