#!/usr/bin/env bash

# stop the script earlier
set -euo pipefail

# remove an old pod if it exists, also
kubectl delete -f sleep_pod.yaml --ignore-not-found=true

# apply our sleep_pod
kubectl apply -f sleep_pod.yaml

# we want to wait until the pod is ready (kubectl get -f sleep_pod.yaml)
if ! kubectl wait --for=condition=ready -f sleep_pod.yaml --timeout=60s; then
  echo "Pod did not become ready in time"
  kubectl describe -f sleep_pod.yaml
  exit 1
fi
echo "Pod is ready"

# check the container id, also remove everythin up to and including ://
# why ? because falco return 83...b8, 12 characters
cluster_id=$(kubectl get -f sleep_pod.yaml -o jsonpath='{.status.containerStatuses[0].containerID}' | sed 's|.*://||' | cut -c1-12)
echo "$cluster_id"

# we defined to return: Warning Process detected: sleep, arguments: infinity in cluster_id
expected_alert="Process detected: sleep, arguments: infinity in ${cluster_id}"

# now check if we found the alert
found=false
# try 20 times
for i in $(seq 1 20); do
  logs=$(kubectl logs -n falco -l app.kubernetes.io/name=falco -c falco --tail=-1)
  if grep -qF "$expected_alert" <<< "$logs"; then
    found=true
    break
  fi
  sleep 1
done

# if we found it, perfect
if [ "$found" = true ]; then
  echo "falco detected the sleep process"
else
  echo "alert not found after 20 trials"
  exit 1
fi