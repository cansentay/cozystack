package config

import (
	"encoding/json"
	"os"
	"testing"

	workers "github.com/cozystack/cozystack/api/workers/v1alpha1"
	"k8s.io/apimachinery/pkg/api/equality"
)

const legacyRenderDir = "../../../hack/testdata/worker-legacy-render/"

// hack/worker-legacy-render_test.bats renders each legacy case on the class
// in classes.json; this pins those classes to what LegacyClass computes, so
// the render proof covers the migration and not a hand-written class.
// UPDATE_LEGACY_CLASSES=1 rewrites the file.
func TestLegacyRenderCasesCarryTheirMigrationClasses(t *testing.T) {
	raw, err := os.ReadFile(legacyRenderDir + "cases.json")
	if err != nil {
		t.Fatal(err)
	}
	var cases []struct {
		Name   string         `json:"name"`
		Values map[string]any `json:"values"`
		Omit   []string       `json:"omit"`
	}
	if err = json.Unmarshal(raw, &cases); err != nil {
		t.Fatal(err)
	}
	type class struct {
		Name   string                  `json:"name"`
		Spec   workers.WorkerClassSpec `json:"spec"`
		Remove []string                `json:"remove"`
	}
	got := map[string]class{}
	for _, tc := range cases {
		pool := map[string]any{"cluster": "k", "version": "v1.35"}
		for k, v := range tc.Values {
			pool[k] = v
		}
		for _, k := range tc.Omit {
			delete(pool, k)
		}
		name, spec, remove, err := LegacyClass(pool)
		if err != nil {
			t.Fatalf("%s: %v", tc.Name, err)
		}
		got[tc.Name] = class{name, *spec, remove}
	}
	if os.Getenv("UPDATE_LEGACY_CLASSES") == "1" {
		out, _ := json.MarshalIndent(got, "", "  ")
		if err = os.WriteFile(legacyRenderDir+"classes.json", append(out, '\n'), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	raw, err = os.ReadFile(legacyRenderDir + "classes.json")
	if err != nil {
		t.Fatal(err)
	}
	pinned := map[string]class{}
	if err = json.Unmarshal(raw, &pinned); err != nil {
		t.Fatal(err)
	}
	if !equality.Semantic.DeepEqual(got, pinned) {
		t.Fatalf("classes.json is not what LegacyClass computes; rerun with UPDATE_LEGACY_CLASSES=1")
	}
}
