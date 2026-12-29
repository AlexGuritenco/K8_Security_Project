#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ "${1:-}" = "--cleanup" ]; then
  kubectl delete pod isolation-test -n default --ignore-not-found
  kubectl delete networkpolicy falco-quarantine-deny-all -n default --ignore-not-found
  kubectl delete deploy,svc,sa,servicemonitor falco-isolator -n falco --ignore-not-found
  kubectl delete cm falco-isolator-script -n falco --ignore-not-found
  kubectl delete clusterrole,clusterrolebinding falco-isolator --ignore-not-found
  helm uninstall monitoring -n monitoring 2>/dev/null || true
  kubectl delete ns monitoring --ignore-not-found
  exit 0
fi

# 1. Prometheus + Grafana (with anonymous Viewer access so the dashboard opens directly)
echo "==> [1/4] Prometheus & Grafana..."
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
helm repo add falcosecurity https://falcosecurity.github.io/charts --force-update
helm repo update

helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace --wait --timeout 5m -f - <<'EOF'
alertmanager: { enabled: false }
kubeEtcd: { enabled: false }
kubeControllerManager: { enabled: false }
kubeScheduler: { enabled: false }
kubeProxy: { enabled: false }
prometheus:
  prometheusSpec:
    retention: 6h
    serviceMonitorSelectorNilUsesHelmValues: false
    serviceMonitorSelector: { matchLabels: { release: monitoring } }
grafana:
  adminPassword: admin
  defaultDashboardsEnabled: false
  grafana.ini: { auth.anonymous: { enabled: true, org_role: Viewer } }
  sidecar: { dashboards: { enabled: true, label: grafana_dashboard, labelValue: "1", searchNamespace: monitoring } }
EOF

kubectl apply -f - <<'EOF'
apiVersion: v1
kind: ConfigMap
metadata: { name: falco-dashboard, namespace: monitoring, labels: { grafana_dashboard: "1" } }
data:
  falco.json: |-
    {
      "uid": "falco-poc", "title": "Falco Security PoC", "refresh": "10s", "schemaVersion": 39,
      "time": { "from": "now-1h", "to": "now" },
      "panels": [
        { "id": 1, "title": "Total Falco Alerts", "type": "stat", "gridPos": { "h": 5, "w": 8, "x": 0, "y": 0 }, "datasource": { "type": "prometheus", "uid": "prometheus" }, "targets": [{ "expr": "sum(falcosecurity_falco_rules_matches_total) or vector(0)", "refId": "A" }] },
        { "id": 2, "title": "Critical Alerts", "type": "stat", "gridPos": { "h": 5, "w": 8, "x": 8, "y": 0 }, "datasource": { "type": "prometheus", "uid": "prometheus" }, "targets": [{ "expr": "sum(falcosecurity_falco_rules_matches_total{priority=~\"(?i)(critical|alert|emergency)\"}) or vector(0)", "refId": "A" }] },
        { "id": 3, "title": "Quarantined Pods", "type": "stat", "gridPos": { "h": 5, "w": 8, "x": 16, "y": 0 }, "datasource": { "type": "prometheus", "uid": "prometheus" }, "targets": [{ "expr": "sum(falco_isolator_pods_quarantined_total) or vector(0)", "refId": "A" }] },
        { "id": 4, "title": "Alerts Over Time", "type": "timeseries", "gridPos": { "h": 10, "w": 24, "x": 0, "y": 5 }, "datasource": { "type": "prometheus", "uid": "prometheus" }, "targets": [{ "expr": "sum by (rule_name, priority) (increase(falcosecurity_falco_rules_matches_total[1m]))", "legendFormat": "{{rule_name}} ({{priority}})", "refId": "A" }] }
      ]
    }
EOF

# 2. Pod Isolator (RBAC + Deployment + ServiceMonitor)
echo "==> [2/4] Pod-Isolator..."
kubectl create ns falco --dry-run=client -o yaml | kubectl apply -f -
kubectl create cm falco-isolator-script --from-file=isolator.py="${DIR}/isolator.py" -n falco --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: ServiceAccount
metadata: { name: falco-isolator, namespace: falco }
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata: { name: falco-isolator }
rules:
  - { apiGroups: [""], resources: ["pods"], verbs: ["get", "patch"] }
  - { apiGroups: ["networking.k8s.io"], resources: ["networkpolicies"], verbs: ["get", "create"] }
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata: { name: falco-isolator }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: falco-isolator }
subjects: [{ kind: ServiceAccount, name: falco-isolator, namespace: falco }]
---
apiVersion: apps/v1
kind: Deployment
metadata: { name: falco-isolator, namespace: falco }
spec:
  replicas: 1
  selector: { matchLabels: { app: falco-isolator } }
  template:
    metadata: { labels: { app: falco-isolator } }
    spec:
      serviceAccountName: falco-isolator
      containers:
        - { name: isolator, image: python:3.12-alpine, command: ["python3", "/app/isolator.py"], ports: [{ name: http, containerPort: 8080 }], volumeMounts: [{ name: script, mountPath: /app }] }
      volumes: [{ name: script, configMap: { name: falco-isolator-script } }]
---
apiVersion: v1
kind: Service
metadata: { name: falco-isolator, namespace: falco, labels: { app: falco-isolator } }
spec:
  selector: { app: falco-isolator }
  ports: [{ name: http, port: 8080, targetPort: http }]
---
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata: { name: falco-isolator, namespace: falco, labels: { release: monitoring } }
spec:
  selector: { matchLabels: { app: falco-isolator } }
  endpoints: [{ port: http, path: /metrics, interval: 15s }]
EOF
kubectl rollout status deploy/falco-isolator -n falco --timeout=2m

# 3. Falco + Falcosidekick UI + Webhook + CRITICAL test rule
echo "==> [3/4] Falco & Falcosidekick UI..."
helm upgrade --install falco falcosecurity/falco -n falco --create-namespace \
  --set driver.kind=modern_ebpf --set tty=true -f "${DIR}/falco_rule.yaml" -f - <<'EOF'
metrics: { enabled: true }
serviceMonitor: { create: true, labels: { release: monitoring } }
falco:
  json_output: true
  webserver: { enabled: true, prometheus_metrics_enabled: true }
  metrics: { enabled: true, rules_counters_enabled: true }
falcosidekick:
  enabled: true
  webui: { enabled: true, user: "admin:admin" }
  serviceMonitor: { enabled: true, labels: { release: monitoring } }
  config: { webhook: { address: "http://falco-isolator.falco.svc.cluster.local:8080/webhook", minimumpriority: "critical" } }
customRules:
  poc_critical.yaml: |-
    - rule: poc_critical_trigger
      desc: Demo CRITICAL rule for pod quarantine
      condition: evt.type in (open, openat, openat2, creat) and container.id != host and fd.name = /tmp/trigger_quarantine
      output: "CRITICAL trigger (pod=%k8s.pod.name ns=%k8s.ns.name)"
      priority: CRITICAL
EOF
kubectl rollout status ds/falco deploy/falco-falcosidekick deploy/falco-falcosidekick-ui -n falco --timeout=3m

# 4. Trigger demo alert & open Grafana
echo "==> [4/4] Demo-Alert & Browser..."
kubectl delete pod isolation-test -n default --ignore-not-found >/dev/null
kubectl run isolation-test -n default --image=ubuntu:24.04 --restart=Never -- sleep infinity
kubectl wait --for=condition=ready pod/isolation-test -n default --timeout=60s
kubectl exec isolation-test -n default -- touch /tmp/trigger_quarantine
sleep 3
kubectl get pod isolation-test -n default --show-labels
kubectl get networkpolicy falco-quarantine-deny-all -n default 2>/dev/null || true

trap 'kill ${PF1:-} ${PF2:-} 2>/dev/null || true' EXIT INT TERM
kubectl port-forward svc/monitoring-grafana 3000:80 -n monitoring >/dev/null 2>&1 & PF1=$!
kubectl port-forward svc/falco-falcosidekick-ui 2802:2802 -n falco >/dev/null 2>&1 & PF2=$!
sleep 3

URL="http://localhost:3000/d/falco-poc"
echo -e "\nGrafana: $URL\nFalcosidekick UI: http://localhost:2802 (admin/admin)\nCtrl+C zum Beenden | ./observability_demo.sh --cleanup"
(explorer.exe "$URL" || xdg-open "$URL" || open "$URL") >/dev/null 2>&1 || true
wait
