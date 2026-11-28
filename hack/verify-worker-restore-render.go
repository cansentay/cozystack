//go:build ignore

package main

import (
	"encoding/json"
	"fmt"
	"os"
	"sort"

	"github.com/cozystack/cozystack/internal/kubernetesworker/restore"
)

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: verify-worker-restore-render pairs.json")
		os.Exit(1)
	}
	raw, err := os.ReadFile(os.Args[1])
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	var pairs map[string]struct {
		Current  string `json:"current"`
		Previous string `json:"previous"`
	}
	if err = json.Unmarshal(raw, &pairs); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	if len(pairs) == 0 {
		fmt.Fprintln(os.Stderr, "no render proofs supplied")
		os.Exit(1)
	}
	names := make([]string, 0, len(pairs))
	for name := range pairs {
		names = append(names, name)
	}
	sort.Strings(names)
	for _, name := range names {
		pair := pairs[name]
		if err = restore.VerifyRendered([]byte(pair.Current), []byte(pair.Previous)); err != nil {
			fmt.Fprintf(os.Stderr, "%s: %v\n", name, err)
			os.Exit(1)
		}
		fmt.Println(name + ": restoration proof passed")
	}
}
