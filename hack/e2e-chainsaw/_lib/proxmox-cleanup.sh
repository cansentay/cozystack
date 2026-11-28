#!/usr/bin/env bash

cozy_cleanup_proxmox_suite() {
  local context="${1:?context required}" namespace="${2:?namespace required}" kubeconfig="${3:-}"
  local rc=0 remaining uid uid_file
  local -a args=(--context "$context")
  if [ -n "$kubeconfig" ]; then args+=(--kubeconfig "$kubeconfig"); fi
  kubectl "${args[@]}" delete kubernetesnodes.apps.cozystack.io --namespace "$namespace" --all --ignore-not-found --wait=true --timeout=5m || rc=1
  kubectl "${args[@]}" delete kubernetes.apps.cozystack.io --namespace "$namespace" --all --ignore-not-found --wait=true --timeout=5m || rc=1
  kubectl "${args[@]}" delete tenant.apps.cozystack.io e2eproxmox --namespace tenant-root --ignore-not-found --wait=true --timeout=5m || rc=1
  [ "$rc" -eq 0 ] || return "$rc"
  remaining=$(kubectl "${args[@]}" get helmreleases --namespace "$namespace" --selector apps.cozystack.io/application.kind=KubernetesNodes --output name) || return 1
  if [ -n "$remaining" ]; then
    echo 'pool HelmReleases remain; retaining the suite WorkerClass' >&2
    return 1
  fi
  uid_file="${COZY_PROXMOX_WORKDIR:-${RUNNER_TEMP:-${TMPDIR:-/tmp}}}/proxmox-e2e-workerclass.uid"
  if [ ! -s "$uid_file" ]; then
    echo 'no suite-created WorkerClass UID recorded; leaving classes untouched' >&2
    return 0
  fi
  uid=$(cat "$uid_file")
  if [ ! -s "${uid_file%workerclass.uid}writes-complete.uid" ] || [ "$(cat "${uid_file%workerclass.uid}writes-complete.uid")" != "$uid" ]; then
    echo 'suite writes did not complete; retaining the suite WorkerClass for operator cleanup' >&2
    return 1
  fi
  case "$uid" in *[!a-zA-Z0-9-]*|'') echo 'invalid suite WorkerClass UID; retaining the class' >&2; return 1 ;; esac
  # The caller has finished all suite writes. Completed pool deletion alone
  # would not exclude a concurrent admission request that has not persisted yet.
  kubectl "${args[@]}" delete workerclass e2e-proxmox-worker --ignore-not-found --wait=false || return 1
  kubectl "${args[@]}" patch workerclass e2e-proxmox-worker --type=json --patch "[{\"op\":\"test\",\"path\":\"/metadata/uid\",\"value\":\"$uid\"},{\"op\":\"test\",\"path\":\"/metadata/finalizers\",\"value\":[\"cozystack.io/workerclass-in-use\"]},{\"op\":\"remove\",\"path\":\"/metadata/finalizers/0\"}]" || return 1
  : > "$uid_file"
}
