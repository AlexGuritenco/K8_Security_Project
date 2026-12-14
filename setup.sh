#!/usr/bin/env bash

# stop the script earlier
set -euo pipefail

echo "Starting the script..."

# check if minikube, kubectl and helm are installed
for tool in minikube kubectl helm; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "$tool is not installed, installing..."
    brew install "$tool"
  else
    echo "$tool is already installed"
  fi
done

# check if docker is running or not
if ! docker info >/dev/null 2>&1; then
  echo "Docker is not running, open Docker Desktop first"
  exit 1
fi

# check the minikube status
if ! minikube status -p minikube >/dev/null 2>&1; then
    echo "Starting Minikube..."
    minikube start -p minikube --driver=docker
else
    echo "Minikube is already running"
fi

# use minikube
kubectl config use-context minikube
kubectl get nodes

# add falcosecurity to helm
helm repo add falcosecurity https://falcosecurity.github.io/charts --force-update

# update helm
helm repo update

# install falco
# add Falco Helm deployment (modern_ebpf) as proposal.md
helm upgrade --install falco falcosecurity/falco \
    --namespace falco --create-namespace \
    --set driver.kind=modern_ebpf \
    --set tty=true \
    -f falco_rule.yaml


echo "Waiting for Falco to be ready..."
# 2 min timeout
kubectl rollout status daemonset/falco -n falco --timeout=2m
echo "Done!"