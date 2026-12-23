// Command check does the health and network checks that a shell would do, for images that have none.
package main

import (
	"fmt"
	"io"
	"net"
	"os"
	"strconv"
	"strings"
	"time"
)

const usage = `usage:
  check connected          succeeds if a TCP connection is open
  check listening <port>   succeeds if a program is listening on the port
  check reach <host:port>  succeeds if the address accepts a TCP connection`

// Connection states in /proc/net/tcp.
const (
	established = "01"
	listen      = "0A"
)

// The kernel's lists of TCP sockets.
var socketFiles = []string{"/proc/net/tcp", "/proc/net/tcp6"}

// sockets calls match with the local port and state of each TCP socket until it returns true.
func sockets(files []string, match func(port uint64, state string) bool) bool {
	for _, file := range files {
		data, err := os.ReadFile(file)
		if err != nil {
			continue // no IPv6
		}
		for _, line := range strings.Split(string(data), "\n") {
			fields := strings.Fields(line)
			if len(fields) < 4 {
				continue
			}
			_, hex, _ := strings.Cut(fields[1], ":")
			port, err := strconv.ParseUint(hex, 16, 16)
			if err == nil && match(port, fields[3]) {
				return true
			}
		}
	}
	return false
}

// run does the check that args ask for and returns the exit code: 0 passed, 1 failed, 2 wrong arguments.
func run(args, files []string, stdout, stderr io.Writer) int {
	fail := func(code int, message string) int {
		fmt.Fprintln(stderr, message)
		return code
	}
	switch {
	case len(args) == 1 && args[0] == "connected":
		if !sockets(files, func(_ uint64, state string) bool { return state == established }) {
			return fail(1, "not connected")
		}
	case len(args) == 2 && args[0] == "listening":
		want, err := strconv.ParseUint(args[1], 10, 16)
		if err != nil {
			return fail(2, usage)
		}
		if !sockets(files, func(port uint64, state string) bool { return state == listen && port == want }) {
			return fail(1, "not listening on "+args[1])
		}
	case len(args) == 2 && args[0] == "reach":
		conn, err := net.DialTimeout("tcp", args[1], 5*time.Second)
		if err != nil {
			return fail(1, err.Error())
		}
		conn.Close()
		fmt.Fprintln(stdout, "open")
	default:
		return fail(2, usage)
	}
	return 0
}

func main() {
	os.Exit(run(os.Args[1:], socketFiles, os.Stdout, os.Stderr))
}
