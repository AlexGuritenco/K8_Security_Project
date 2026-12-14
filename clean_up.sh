#!/usr/bin/env bash

# stop the script earlier
set -euo pipefail

# I added ths one only in case we want to stop minikube directly
pod_name=$(kubectl get -f sleep_pod.yaml -o jsonpath='{.metadata.name}')
kubectl delete -f sleep_pod.yaml --ignore-not-found
echo "deleted the pod with name ${pod_name}"

# uninstall falco
helm -n falco uninstall falco
echo "falco was uninstalled"

# stop minikube
minikube stop
echo "minikube was stopped"