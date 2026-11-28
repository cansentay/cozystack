#!/usr/bin/env bats
# A pool created before WorkerClass must render what the chart before
# WorkerClass rendered for it, and so must the same pool once the migration has
# moved it onto its class. legacy-digests.json holds the digests of the earlier
# chart's render of each case in cases.json, taken once from that chart; the
# classes come from classes.json, which a Go test pins to what the migration
# computes.

load test_helper

@test "pools without a class and pools moved onto their class render as before WorkerClass" {
  legacy_tmp="$(mktemp -d)"
  legacy_root="$(pwd)"
  rc=0
  python3 -I hack/testdata/worker-legacy-render/render.py "${legacy_root}/packages/apps/kubernetes-nodes" "${legacy_root}/hack/testdata/worker-legacy-render" "${legacy_tmp}" legacy,classed > "${legacy_tmp}/actual.json" || rc=$?
  if [ "${rc}" -eq 0 ]; then
    python3 -I - "${legacy_root}/hack/testdata/worker-legacy-render/legacy-digests.json" "${legacy_tmp}/actual.json" <<'PY' || rc=$?
import json, sys
want = json.load(open(sys.argv[1]))
got = json.load(open(sys.argv[2]))
bad = [f"{case} ({mode})" for case in sorted(set(want) | set(got)) for mode in ("legacy", "classed") if got.get(case, {}).get(mode) != want.get(case)]
if bad:
    sys.exit("render differs from the chart before WorkerClass: " + ", ".join(bad))
PY
  fi
  python3 -I - "${legacy_tmp}" <<'PY'
import shutil, sys
shutil.rmtree(sys.argv[1])
PY
  [ "${rc}" -eq 0 ]
}
