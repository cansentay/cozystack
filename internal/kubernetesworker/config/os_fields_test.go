package config

import (
	"bytes"
	"os"
	"strings"
	"testing"
)

// The kubernetes-nodes chart refuses the OS fields on a pool with a class
// by its own list.
func TestThePoolChartRefusesEveryOSField(t *testing.T) {
	raw, err := os.ReadFile("../../../packages/apps/kubernetes-nodes/templates/_workerclass.tpl")
	if err != nil {
		t.Fatal(err)
	}
	for _, field := range OSFields {
		object, key, nested := strings.Cut(field, ".")
		want := `"` + field + `"`
		if nested {
			want = `hasKey ($raw.` + object + ` | default dict) "` + key + `"`
		}
		if !bytes.Contains(raw, []byte(want)) {
			t.Errorf("the chart does not refuse %s", field)
		}
	}
}
