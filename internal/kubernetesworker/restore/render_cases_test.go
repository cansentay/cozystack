package restore

import (
	"encoding/json"
	"os"
	"testing"

	workers "github.com/cozystack/cozystack/api/workers/v1alpha1"
	"github.com/cozystack/cozystack/internal/kubernetesworker/config"
	"k8s.io/apimachinery/pkg/api/equality"
)

// The render oracle consumes these values, so pin them to the production
// restore function rather than a second implementation in the test script.
// UPDATE_RESTORE_CASES=1 regenerates the fixtures after Prepare changes.
func TestRestoreRenderCasesMatchPrepare(t *testing.T) {
	const dir = "../../../hack/testdata/worker-restore-render/"
	type renderCase struct {
		Name      string         `json:"name"`
		Values    map[string]any `json:"values"`
		UnusedURL string         `json:"unusedURL"`
	}
	type migration struct {
		Name   string                  `json:"name"`
		Spec   workers.WorkerClassSpec `json:"spec"`
		Remove []string                `json:"remove"`
	}
	cases := []renderCase{}
	classes := map[string]migration{}
	for _, source := range []struct{ name, url string }{
		{"empty", ""}, {"non-http", "ftp://unused.example.com"}, {"valid", "https://unused.example.com"},
	} {
		for _, ca := range []struct{ name, pem string }{
			{"no-ca", ""}, {"ca", "-----BEGIN CERTIFICATE-----\nTUlJQg==\n-----END CERTIFICATE-----"},
		} {
			label := source.name + "-url-" + ca.name
			spec := &workers.WorkerClassSpec{Bootstrap: workers.BootstrapTalos, Talos: workers.TalosSettings{
				Version: "v1.13.12", SchematicID: "ce4c980550dd2ab1b17bbf2b08801c7eb59418eafe8f279833297925d67c7515",
				ImageFactoryURL: source.url, ImageFactoryCA: ca.pem, InstallerRepository: "factory.talos.dev/installer",
			}, Substrates: &workers.Substrates{Proxmox: &workers.ProxmoxSource{TemplateTags: []string{"talos-v1.13.12"}}}}
			name := "hoster-restore-" + label
			pool := map[string]any{config.ClassField: name, "cluster": "k", "version": "v1.35", "substrate": "proxmox", "proxmox": map[string]any{
				"network": map[string]any{"bridge": "vmbr0"}, "dnsServers": []any{"192.0.2.53"}, "full": false,
			}}
			prepared, err := Prepare(spec, pool)
			if err != nil {
				t.Fatalf("%s: %v", label, err)
			}
			cases = append(cases, renderCase{label, prepared, source.url})
			classes[label] = migration{name, *spec, config.OSSettings(prepared)}
		}
	}
	for file, want := range map[string]any{"cases.json": cases, "classes.json": classes} {
		wantJSON, err := json.MarshalIndent(want, "", "  ")
		if err != nil {
			t.Fatal(err)
		}
		if os.Getenv("UPDATE_RESTORE_CASES") == "1" {
			if err = os.WriteFile(dir+file, append(wantJSON, '\n'), 0o644); err != nil {
				t.Fatal(err)
			}
		}
		raw, err := os.ReadFile(dir + file)
		if err != nil {
			t.Fatal(err)
		}
		var got, expected any
		if err = json.Unmarshal(raw, &got); err != nil {
			t.Fatal(err)
		}
		if err = json.Unmarshal(wantJSON, &expected); err != nil {
			t.Fatal(err)
		}
		if !equality.Semantic.DeepEqual(got, expected) {
			t.Fatalf("%s differs from production Prepare; regenerate with UPDATE_RESTORE_CASES=1", file)
		}
	}
}
