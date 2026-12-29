#!/usr/bin/env python3
"""Minimal webhook: isolates pods (label + deny-all NetworkPolicy) on CRITICAL+ Falco alerts."""

import json, os, ssl, urllib.error, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HIGH = {"CRITICAL", "ALERT", "EMERGENCY"}
SKIP_NS = {"kube-system", "kube-public", "kube-node-lease", "falco", "monitoring", "calico-system"}
LABEL = "security.falco.org/quarantined"
POLICY = "falco-quarantine-deny-all"

API = f"https://{os.environ['KUBERNETES_SERVICE_HOST']}:{os.environ['KUBERNETES_SERVICE_PORT']}"
TOKEN = open("/var/run/secrets/kubernetes.io/serviceaccount/token").read().strip()
CTX = ssl.create_default_context(cafile="/var/run/secrets/kubernetes.io/serviceaccount/ca.crt")
count = {}


def k8s(method, path, body, ctype="application/json"):
    req = urllib.request.Request(
        API + path,
        data=json.dumps(body).encode(),
        headers={"Authorization": f"Bearer {TOKEN}", "Content-Type": ctype},
        method=method,
    )
    try:
        return urllib.request.urlopen(req, context=CTX, timeout=10).status
    except urllib.error.HTTPError as e:
        return e.code


def isolate(ns, pod):
    netpol = {
        "apiVersion": "networking.k8s.io/v1",
        "kind": "NetworkPolicy",
        "metadata": {"name": POLICY, "namespace": ns},
        "spec": {"podSelector": {"matchLabels": {LABEL: "true"}}, "policyTypes": ["Ingress", "Egress"]},
    }
    st = k8s("POST", f"/apis/networking.k8s.io/v1/namespaces/{ns}/networkpolicies", netpol)
    if st not in (200, 201, 409):
        raise RuntimeError(f"NetworkPolicy HTTP {st}")

    patch = {"metadata": {"labels": {LABEL: "true"}}}
    st = k8s("PATCH", f"/api/v1/namespaces/{ns}/pods/{pod}", patch, "application/strategic-merge-patch+json")
    if st not in (200, 201):
        raise RuntimeError(f"Pod patch HTTP {st}")

    count[ns] = count.get(ns, 0) + 1
    print(f"Isolated {ns}/{pod}", flush=True)


class Handler(BaseHTTPRequestHandler):
    def reply(self, code, data, ctype="application/json"):
        body = data if isinstance(data, bytes) else data.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/healthz":
            return self.reply(200, '{"ok":true}')
        if self.path == "/metrics":
            lines = ["# TYPE falco_isolator_pods_quarantined_total counter"]
            lines += [f'falco_isolator_pods_quarantined_total{{namespace="{ns}"}} {n}' for ns, n in count.items()]
            return self.reply(200, "\n".join(lines) + "\n", "text/plain")
        self.reply(404, "not found")

    def do_POST(self):
        if self.path != "/webhook":
            return self.reply(404, "not found")
        ev = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))
        fields = ev.get("output_fields") or {}
        ns, pod = fields.get("k8s.ns.name", ""), fields.get("k8s.pod.name", "")
        if ev.get("priority", "").upper() not in HIGH or not ns or not pod or ns in SKIP_NS:
            return self.reply(200, '{"action":"skipped"}')
        isolate(ns, pod)
        self.reply(200, '{"action":"isolated"}')

    def log_message(self, *_):
        pass


if __name__ == "__main__":
    print("falco-isolator listening on :8080", flush=True)
    ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
