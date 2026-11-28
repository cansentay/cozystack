#!/usr/bin/env bats

load test_helper

setup() {
  strict_setup
  export COZY_PROXMOX_WORKDIR="$BATS_TEST_TMPDIR/work"
  export CLEANUP_CALLS="$BATS_TEST_TMPDIR/calls"
  mkdir -p "$COZY_PROXMOX_WORKDIR" "$BATS_TEST_TMPDIR/bin"
  printf 'suite-class-uid\n' > "$COZY_PROXMOX_WORKDIR/proxmox-e2e-workerclass.uid"
  printf 'suite-class-uid\n' > "$COZY_PROXMOX_WORKDIR/proxmox-e2e-writes-complete.uid"
  cat > "$BATS_TEST_TMPDIR/bin/kubectl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$CLEANUP_CALLS"
case "$*" in
 *"delete kubernetesnodes.apps.cozystack.io"*) [ "${FAIL_POOL_DELETE:-false}" != true ] ;;
 *"patch workerclass"*)
   while [ "$1" != --patch ]; do shift; done
   shift
   printf '%s' "$1" | jq --exit-status --arg uid "${ACTUAL_CLASS_UID:-suite-class-uid}" --argjson finalizers "${ACTUAL_FINALIZERS:-[\"cozystack.io/workerclass-in-use\"]}" '.[0].op == "test" and .[0].path == "/metadata/uid" and .[0].value == $uid and .[1].op == "test" and .[1].path == "/metadata/finalizers" and .[1].value == $finalizers' >/dev/null ;;
 *"get helmreleases"*) printf '%s\n' "${REMAINING_POOLS:-}" ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/kubectl"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

cleanup_suite() {
  . "$BATS_TEST_DIRNAME/e2e-chainsaw/_lib/proxmox-cleanup.sh"
  cozy_cleanup_proxmox_suite test tenant-e2eproxmox
}

@test "suite class cleanup follows completed pool deletion and checks its UID" {
  cleanup_suite
  [ "$(wc -l < "$CLEANUP_CALLS" | tr -d ' ')" = 6 ]
  sed -n '1p' "$CLEANUP_CALLS" | grep -q '^--context test delete kubernetesnodes.apps.cozystack.io '
  sed -n '4p' "$CLEANUP_CALLS" | grep -q '^--context test get helmreleases '
  sed -n '5p' "$CLEANUP_CALLS" | grep -q 'delete workerclass e2e-proxmox-worker .*--wait=false'
  sed -n '6p' "$CLEANUP_CALLS" | grep -q 'patch workerclass e2e-proxmox-worker .*test.*metadata/uid.*suite-class-uid.*test.*metadata/finalizers.*cozystack.io/workerclass-in-use.*remove'
}

@test "failed pool deletion cannot release a class" {
  export FAIL_POOL_DELETE=true
  run cleanup_suite
  [ "$status" -ne 0 ]
  grep -q 'delete kubernetesnodes.apps.cozystack.io' "$CLEANUP_CALLS"
  if grep -q 'patch workerclass\|delete workerclass' "$CLEANUP_CALLS"; then false; fi
}

@test "remaining pool releases prevent class cleanup" {
  export REMAINING_POOLS=pool-release
  run cleanup_suite
  [ "$status" -ne 0 ]
  grep -q 'delete kubernetesnodes.apps.cozystack.io' "$CLEANUP_CALLS"
  if grep -q 'patch workerclass\|delete workerclass' "$CLEANUP_CALLS"; then false; fi
}

@test "without a class UID created by this suite cleanup does not touch classes" {
  printf '' > "$COZY_PROXMOX_WORKDIR/proxmox-e2e-workerclass.uid"
  cleanup_suite
  if grep -q 'patch workerclass\|delete workerclass' "$CLEANUP_CALLS"; then false; fi
}

@test "foreign class UID prevents finalizer removal" {
  export ACTUAL_CLASS_UID=foreign-class-uid
  run cleanup_suite
  [ "$status" -ne 0 ]
  [ -s "$COZY_PROXMOX_WORKDIR/proxmox-e2e-workerclass.uid" ]
  grep -q 'patch workerclass' "$CLEANUP_CALLS"
}

@test "another finalizer prevents removal of the suite finalizer" {
  export ACTUAL_FINALIZERS='["cozystack.io/workerclass-in-use","example.com/other"]'
  run cleanup_suite
  [ "$status" -ne 0 ]
  [ -s "$COZY_PROXMOX_WORKDIR/proxmox-e2e-workerclass.uid" ]
  grep -q 'patch workerclass' "$CLEANUP_CALLS"
}

@test "interrupted suite retains its class despite completed pool deletion" {
  printf '' > "$COZY_PROXMOX_WORKDIR/proxmox-e2e-writes-complete.uid"
  run cleanup_suite
  [ "$status" -ne 0 ]
  grep -q 'get helmreleases' "$CLEANUP_CALLS"
  if grep -q 'patch workerclass\|delete workerclass' "$CLEANUP_CALLS"; then false; fi
}
