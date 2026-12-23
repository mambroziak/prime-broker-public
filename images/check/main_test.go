package main

import (
	"net"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const header = "  sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode\n"

// Lines as the kernel writes them. 1B58 is port 7000, 01BB is 443.
const (
	listening7000  = "   0: 00000000:1B58 00000000:0000 0A 00000000:00000000 00:00000000 00000000 65534        0 11 1\n"
	listening7000v = "   0: 00000000000000000000000000000000:1B58 00000000000000000000000000000000:0000 0A 00000000:00000000 00:00000000 00000000 65534        0 12 1\n"
	connected443   = "   1: 0200000A:C350 0300000A:01BB 01 00000000:00000000 00:00000000 00000000 65534        0 13 1\n"
	connecting443  = "   1: 0200000A:C350 0300000A:01BB 02 00000000:00000000 00:00000000 00000000 65534        0 14 1\n"
	closing443     = "   1: 0200000A:C350 0300000A:01BB 06 00000000:00000000 00:00000000 00000000 65534        0 15 1\n"
	accepted7000   = "   2: 0200000A:1B58 0300000A:C350 01 00000000:00000000 00:00000000 00000000 65534        0 16 1\n"
)

func TestSocketChecks(t *testing.T) {
	const missing = "-"
	tests := []struct {
		name      string
		args      string
		tcp, tcp6 string
		want      int
	}{
		{"connected", "connected", header + connected443, header, 0},
		{"connected over IPv6 only", "connected", header, header + connected443, 0},
		{"connected without IPv6 support", "connected", header + connected443, missing, 0},
		{"no sockets", "connected", header, header, 1},
		{"still connecting", "connected", header + connecting443, header, 1},
		{"closing", "connected", header + closing443, header, 1},
		{"listening isn't connected", "connected", header + listening7000, header, 1},
		{"no socket lists at all", "connected", missing, missing, 1},
		{"empty and cut-off lines", "connected", header + "\n  1: 0200000A\n  2: x:zz y 01\n", "", 1},

		{"listening", "listening 7000", header + listening7000, header, 0},
		{"listening over IPv6", "listening 7000", header, header + listening7000v, 0},
		{"listening on another port", "listening 7001", header + listening7000, header, 1},
		{"a connection on the port isn't listening", "listening 7000", header + accepted7000, header, 1},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			dir := t.TempDir()
			files := []string{filepath.Join(dir, "tcp"), filepath.Join(dir, "tcp6")}
			for i, content := range []string{test.tcp, test.tcp6} {
				if content == missing {
					continue
				}
				if err := os.WriteFile(files[i], []byte(content), 0o600); err != nil {
					t.Fatal(err)
				}
			}
			var stdout, stderr strings.Builder
			if got := run(strings.Fields(test.args), files, &stdout, &stderr); got != test.want {
				t.Errorf("exit code %d, want %d (%s)", got, test.want, stderr.String())
			}
			if (stderr.Len() > 0) != (test.want != 0) {
				t.Errorf("exit code %d with message %q", test.want, stderr.String())
			}
		})
	}
}

func TestWrongArguments(t *testing.T) {
	for _, args := range []string{"", "unknown", "connected now", "listening", "listening x", "listening -1", "listening 65536", "reach", "reach a b"} {
		var stdout, stderr strings.Builder
		if got := run(strings.Fields(args), nil, &stdout, &stderr); got != 2 || !strings.Contains(stderr.String(), "usage:") {
			t.Errorf("%q: exit code %d and %q, want 2 and the usage", args, got, stderr.String())
		}
	}
}

func TestReach(t *testing.T) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	address := listener.Addr().String()
	var stdout, stderr strings.Builder
	if got := run([]string{"reach", address}, nil, &stdout, &stderr); got != 0 || stdout.String() != "open\n" {
		t.Errorf("open port: exit code %d, output %q, error %q", got, stdout.String(), stderr.String())
	}
	listener.Close()
	stdout.Reset()
	if got := run([]string{"reach", address}, nil, &stdout, &stderr); got != 1 || stdout.Len() > 0 || stderr.Len() == 0 {
		t.Errorf("closed port: exit code %d, output %q, error %q", got, stdout.String(), stderr.String())
	}
}

// The real lists, on Linux: finds a port this test opens, and stops finding it once it closes.
func TestRealSocketLists(t *testing.T) {
	if _, err := os.Stat(socketFiles[0]); err != nil {
		t.Skip("no " + socketFiles[0])
	}
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	_, port, _ := net.SplitHostPort(listener.Addr().String())
	var out strings.Builder
	if got := run([]string{"listening", port}, socketFiles, &out, &out); got != 0 {
		t.Errorf("open port %s: exit code %d", port, got)
	}
	listener.Close()
	if got := run([]string{"listening", port}, socketFiles, &out, &out); got != 1 {
		t.Errorf("closed port %s: exit code %d", port, got)
	}
}
