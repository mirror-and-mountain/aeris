package reset_test

import (
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

func TestWorkerLoadsSSHSettingsWithEnvironmentOverrides(t *testing.T) {
	root, config, _, env := setupReset(t)
	worker := filepath.Join(root, "worker")
	for _, name := range []string{"worker.sh", "prepare-worker.sh"} {
		data, err := os.ReadFile(filepath.Join("..", name))
		if err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(config, name), data, 0600); err != nil {
			t.Fatal(err)
		}
	}
	if err := os.WriteFile(filepath.Join(worker, "deploy", "create-worker-credentials.sh"), []byte("#!/bin/sh\nexit 1\n"), 0600); err != nil {
		t.Fatal(err)
	}
	for _, path := range []string{"worker/worker.crt", "worker/worker.key", "worker/ca.crt", "worker/token",
		"portal/portal.crt", "portal/portal.key", "portal/ca.crt", "portal/token"} {
		file := filepath.Join(config, "local", "credentials", path)
		if err := os.MkdirAll(filepath.Dir(file), 0700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(file, []byte("fixture"), 0600); err != nil {
			t.Fatal(err)
		}
	}
	bin := t.TempDir()
	for name, content := range map[string]string{
		"go":     "#!/bin/sh\nprintf 'SSH=%s|%s|%s|%s|%s\\n' \"$AERIS_SSH_BIND_ADDRESS\" \"$AERIS_SSH_PUBLIC_HOST\" \"$AERIS_SSH_FIREWALL_MODE\" \"$AERIS_SSH_PORT_START\" \"$AERIS_SSH_PORT_END\"\n",
		"docker": "#!/bin/sh\nexit 0\n",
		"lsof":   "#!/bin/sh\nexit 1\n",
	} {
		if err := os.WriteFile(filepath.Join(bin, name), []byte(content), 0700); err != nil {
			t.Fatal(err)
		}
	}
	for _, spec := range []struct {
		name, settings, bind, host, mode, start, end, expected string
	}{
		{"defaults", "", "", "", "", "", "", "127.0.0.1|localhost|manual|49152|65535"},
		{"persisted settings", "AERIS_SSH_BIND_ADDRESS=192.0.2.10\nAERIS_SSH_PUBLIC_HOST=192.0.2.10\nAERIS_SSH_FIREWALL_MODE=manual\nAERIS_SSH_PORT_START=52000\nAERIS_SSH_PORT_END=52999\n", "", "", "", "", "", "192.0.2.10|192.0.2.10|manual|52000|52999"},
		{"environment overrides", "AERIS_SSH_BIND_ADDRESS=192.0.2.10\nAERIS_SSH_PUBLIC_HOST=192.0.2.10\nAERIS_SSH_FIREWALL_MODE=managed\nAERIS_SSH_PORT_START=52000\nAERIS_SSH_PORT_END=52999\n", "192.0.2.20", "worker.example.com", "manual", "53000", "53999", "192.0.2.20|worker.example.com|manual|53000|53999"},
	} {
		t.Run(spec.name, func(t *testing.T) {
			if err := os.WriteFile(filepath.Join(config, ".env"), []byte("AERIS_WORKER_PATH="+worker+"\n"+spec.settings), 0600); err != nil {
				t.Fatal(err)
			}
			cmd := exec.Command("sh", filepath.Join(config, "worker.sh"))
			cmd.Env = append(append([]string{}, env...), "PATH="+bin+string(os.PathListSeparator)+os.Getenv("PATH"),
				"AERIS_SSH_BIND_ADDRESS="+spec.bind, "AERIS_SSH_PUBLIC_HOST="+spec.host,
				"AERIS_SSH_FIREWALL_MODE="+spec.mode, "AERIS_SSH_PORT_START="+spec.start, "AERIS_SSH_PORT_END="+spec.end)
			output, err := cmd.CombinedOutput()
			if err != nil || !strings.Contains(string(output), "SSH="+spec.expected) {
				t.Fatalf("SSH settings were not preserved: %v\n%s", err, output)
			}
		})
	}
}

func setupReset(t *testing.T) (string, string, string, []string) {
	t.Helper()
	root := t.TempDir()
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	config := filepath.Join(root, ".devcontainer")
	worker := filepath.Join(root, "worker")
	for _, path := range []string{
		filepath.Join(config, "local", "data"),
		filepath.Join(config, "local", "credentials"),
		filepath.Join(config, "local", "linux-worker"),
		filepath.Join(config, "local", "linux-install-worker"),
		filepath.Join(config, "linux-worker"),
		filepath.Join(config, "linux-install-worker"),
		filepath.Join(worker, "cmd", "aeris-dev-reset"),
		filepath.Join(worker, "deploy", "wordpress"),
	} {
		if err := os.MkdirAll(path, 0700); err != nil {
			t.Fatal(err)
		}
	}
	for _, name := range []string{"reset.sh", "worker-profile.sh"} {
		data, err := os.ReadFile(filepath.Join("..", name))
		if err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(config, name), data, 0600); err != nil {
			t.Fatal(err)
		}
	}
	for name, content := range map[string]string{
		filepath.Join(config, ".env"):                              "AERIS_WORKER_PATH=" + worker + "\n",
		filepath.Join(worker, "go.mod"):                            "module fixture\n",
		filepath.Join(worker, "cmd", "aeris-dev-reset", "main.go"): "package main\n",
	} {
		if err := os.WriteFile(name, []byte(content), 0600); err != nil {
			t.Fatal(err)
		}
	}
	bin := t.TempDir()
	log := filepath.Join(t.TempDir(), "commands")
	docker := `#!/bin/sh
echo "docker $*" >> "$RESET_TEST_LOG"
case "$1 $2" in
    "ps --filter") echo abc123 ;;
    "ps -aq") echo abc123; [ "${RESET_TEST_SHARED:-}" != 1 ] || echo def456 ;;
    "inspect -f")
        case "$3" in
            *working_dir*) printf '%s/.devcontainer\n' "$RESET_TEST_ROOT" ;;
            *Mounts*) echo aeris-fixture_aeris-storage-123 ;;
            *) echo abc123 ;;
        esac ;;
    "exec abc123") [ "${RESET_TEST_FAIL_PREFLIGHT:-}" != 1 ] ;;
esac
`
	goScript := `#!/bin/sh
echo "go $*" >> "$RESET_TEST_LOG"
case "$*" in *--check*) [ "${RESET_TEST_FAIL_CHECK:-}" != 1 ] ;; esac
`
	for name, content := range map[string]string{"docker": docker, "go": goScript} {
		if err := os.WriteFile(filepath.Join(bin, name), []byte(content), 0700); err != nil {
			t.Fatal(err)
		}
	}
	env := append(os.Environ(), "PATH="+bin+string(os.PathListSeparator)+os.Getenv("PATH"),
		"RESET_TEST_ROOT="+root, "RESET_TEST_LOG="+log, "AERIS_WORKER_PATH="+worker)
	return root, config, log, env
}

func TestResetRequiresConfirmationAndPreflight(t *testing.T) {
	root, config, log, env := setupReset(t)
	for _, spec := range []struct {
		name string
		args []string
		env  string
	}{
		{"confirmation", nil, ""},
		{"shared storage", []string{"--yes"}, "RESET_TEST_SHARED=1"},
		{"portal preflight", []string{"--yes"}, "RESET_TEST_FAIL_PREFLIGHT=1"},
		{"worker preflight", []string{"--yes"}, "RESET_TEST_FAIL_CHECK=1"},
		{"force shared storage", []string{"--force"}, "RESET_TEST_SHARED=1"},
		{"force portal preflight", []string{"--force"}, "RESET_TEST_FAIL_PREFLIGHT=1"},
		{"force worker preflight", []string{"--force"}, "RESET_TEST_FAIL_CHECK=1"},
	} {
		t.Run(spec.name, func(t *testing.T) {
			_ = os.Remove(log)
			cmd := exec.Command("sh", append([]string{filepath.Join(config, "reset.sh")}, spec.args...)...)
			cmd.Env = append([]string{}, env...)
			if spec.env != "" {
				cmd.Env = append(cmd.Env, spec.env)
			}
			if output, err := cmd.CombinedOutput(); err == nil {
				t.Fatalf("unsafe reset succeeded: %s", output)
			}
			calls, _ := os.ReadFile(log)
			if strings.Contains(string(calls), "docker stop") || strings.Contains(string(calls), "docker volume rm") {
				t.Fatalf("preflight performed destructive operations: %s", calls)
			}
			if _, err := os.Stat(filepath.Join(root, ".devcontainer", "local", "credentials")); err != nil {
				t.Fatalf("preflight removed credentials: %v", err)
			}
		})
	}
}

func TestForceResetPassesForceToBothWorkerSteps(t *testing.T) {
	_, config, log, env := setupReset(t)
	cmd := exec.Command("sh", filepath.Join(config, "reset.sh"), "--force")
	cmd.Env = env
	if output, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("force reset failed: %v\n%s", err, output)
	}
	calls, err := os.ReadFile(log)
	if err != nil {
		t.Fatal(err)
	}
	var workerCalls []string
	for _, line := range strings.Split(string(calls), "\n") {
		if strings.HasPrefix(line, "go run ./cmd/aeris-dev-reset ") {
			workerCalls = append(workerCalls, line)
		}
	}
	if len(workerCalls) != 2 || !strings.Contains(workerCalls[0], "--check --force") ||
		!strings.HasSuffix(workerCalls[1], " --force") || strings.Contains(workerCalls[1], "--check") {
		t.Fatalf("force was not passed to both worker steps: %s", calls)
	}
}

func TestResetTargetsOnlyThisDevcontainer(t *testing.T) {
	root, config, log, env := setupReset(t)
	keep := filepath.Join(config, "local", "unrelated")
	if err := os.Mkdir(keep, 0700); err != nil {
		t.Fatal(err)
	}
	cmd := exec.Command("sh", filepath.Join(config, "reset.sh"), "--yes")
	cmd.Env = env
	if output, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("reset failed: %v\n%s", err, output)
	}
	calls, err := os.ReadFile(log)
	if err != nil {
		t.Fatal(err)
	}
	text := string(calls)
	for _, expected := range []string{"docker stop abc123", "docker rm abc123", "docker volume rm aeris-fixture_aeris-storage-123", "aeris-linux-dev-", "aeris-linux-install-", "go run ./cmd/aeris-dev-reset"} {
		if !strings.Contains(text, expected) {
			t.Fatalf("missing %q in calls:\n%s", expected, text)
		}
	}
	if strings.Index(text, "go run ./cmd/aeris-dev-reset") > strings.Index(text, "docker stop") ||
		strings.LastIndex(text, "go run ./cmd/aeris-dev-reset") > strings.Index(text, "docker volume rm") {
		t.Fatalf("reset steps are out of order:\n%s", text)
	}
	for _, name := range []string{"credentials", "linux-worker", "linux-install-worker"} {
		if _, err := os.Lstat(filepath.Join(root, ".devcontainer", "local", name)); !os.IsNotExist(err) {
			t.Fatalf("%s still exists: %v", name, err)
		}
	}
	if _, err := os.Stat(keep); err != nil {
		t.Fatalf("unrelated state was removed: %v", err)
	}
}
