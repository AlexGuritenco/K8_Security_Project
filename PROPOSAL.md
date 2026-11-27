# Runtime Threat Detection in Kubernetes with Falco

**Course:** Cloud Computing – WS26/27 (JKU Linz)  
**Topic:** Security – Near Real-Time Threat Detection with Falco  

## Group Members & Responsibilities

| Name | Matrikelnummer | Responsibility |
| :--- | :--- | :--- |
| [Student 1 Name] | [kXXXXXXX] | K8s cluster setup (`kind`/`minikube`), Falco Helm deployment (`modern_ebpf`), repo & docs |
| [Student 2 Name] | [kXXXXXXX] | Custom Falco rules (`sleep infinity`, interactive shells, sensitive file access) & tuning |
| [Student 3 Name] | [kXXXXXXX] | Observability (Falcosidekick UI, Prometheus & Grafana) & automated pod isolation PoC |
| [Student 4 Name] | [kXXXXXXX] | Automated attack simulation suite, CPU/memory overhead benchmarks & demo runner |

---

## 1. Project Overview & Scope

Traditional perimeter security cannot effectively monitor dynamic, ephemeral containers in Kubernetes. **Falco** solves this by inspecting Linux kernel syscalls at runtime via eBPF and enriching events with Kubernetes metadata to detect threats in near real time.

### Core Objectives
* **Reproducible Deployment:** Spin up a local multi-node Kubernetes cluster and deploy Falco via Helm using the `modern_ebpf` driver.
* **Suspicious Activity Detection:** Detect `sleep infinity` execution inside containers (the core demo scenario) alongside built-in rules such as unexpected `kubectl exec` shells and `/etc/shadow` reads.

### Extended Scope
* **Observability & Alerting:** Route Falco alerts through **Falcosidekick** to **Falcosidekick UI** and a **Prometheus + Grafana** dashboard.
* **Automated Response (PoC):** Automatically apply a quarantine label / `NetworkPolicy` to isolate pods triggering `CRITICAL` alerts.
* **Performance Evaluation:** Measure CPU, memory, and workload latency overhead with Falco enabled vs. disabled.

---

## 2. Milestones

| Date | Milestone | Deliverable |
| :--- | :--- | :--- |
| **Dec 2, 2026** | **Proposal** | Public GitHub repo initialized with `PROPOSAL.MD` and URL sent to lecturers. |
| **Dec 14, 2026** | **Base Setup** | Automated K8s + Falco Helm setup running; `sleep infinity` alert verified. |
| **Dec 23, 2026** | **Rules & Dashboards** | Custom ruleset, Falcosidekick UI, and Grafana dashboard integrated. |
| **Jan 2, 2027** | **Simulations & Benchmarks** | Attack simulation script, pod isolation PoC, and overhead benchmarks finished. |
| **Jan 6, 2027** | **Final Submission** | Complete `README.md` tutorial, reproducible demo scripts, and final evaluation. |
