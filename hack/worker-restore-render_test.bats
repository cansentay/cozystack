#!/usr/bin/env bats

load test_helper

@test "Proxmox restoration matches the previous chart with unused URLs and optional CA" {
  restore_tmp="$(mktemp -d)"
  rc=0
  python3 -I hack/testdata/worker-legacy-render/render.py "$(pwd)/packages/apps/kubernetes-nodes" "$(pwd)/hack/testdata/worker-restore-render" "$restore_tmp" legacy,classed > "$restore_tmp/actual.json" || rc=$?
  if [ "$rc" -eq 0 ]; then
    yq --output-format=json '.' "$restore_tmp/chart/tests/__snapshot__/legacy_test.yaml.snap" > "$restore_tmp/snapshots.json" || rc=$?
  fi
  if [ "$rc" -eq 0 ]; then
    python3 -I - "$(pwd)/hack/testdata/worker-restore-render" "$restore_tmp" <<'PY' || rc=$?
import json, pathlib, sys
fixtures, temp = map(pathlib.Path, sys.argv[1:])
expected = json.loads((fixtures / 'legacy-digests.json').read_text())
actual = json.loads((temp / 'actual.json').read_text())
snapshots = json.loads((temp / 'snapshots.json').read_text())
cases = {case['name']: case for case in json.loads((fixtures / 'cases.json').read_text())}
pairs = {}
assert set(actual) == set(expected) == set(cases), 'incomplete restore corpus'
for name in sorted(expected):
    assert actual[name]['classed'] == actual[name]['legacy'] == expected[name], name + ': differs from the previous chart'
    current = '\n---\n'.join(snapshots[name + ' / classed'].values())
    previous = '\n---\n'.join(snapshots[name + ' / legacy'].values())
    assert 'kind: ProxmoxMachineTemplate\n' in current, name + ': no Proxmox template'
    assert 'kind: KubevirtMachineTemplate\n' not in current, name + ': HTTP VM import path present'
    assert 'kind: DataVolume\n' not in current, name + ': standalone disk import present'
    for url in (cases[name]['unusedURL'], cases[name]['values']['talos']['imageFactoryURL']):
        if url:
            assert url not in current and url not in previous, name + ': unused URL reached runtime output'
    pairs[name] = {'current': current, 'previous': previous}
(temp / 'pairs.json').write_text(json.dumps(pairs))
PY
  fi
  if [ "$rc" -eq 0 ]; then
    go run hack/verify-worker-restore-render.go "$restore_tmp/pairs.json" || rc=$?
  fi
  python3 -I - "$restore_tmp" <<'PY'
import shutil, sys
shutil.rmtree(sys.argv[1])
PY
  [ "$rc" -eq 0 ]
}
