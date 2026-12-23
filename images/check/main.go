// Command check does the health and network checks that a shell would do, for images that have none.
package main

import (
	"fmt"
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

// sockets calls match with the local port and state of each TCP socket until it returns true.
func sockets(match func(port uint64, state string) bool) bool {
	for _, file := range []string{"/proc/net/tcp", "/proc/net/tcp6"} {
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

func fail(code int, message string) {
	fmt.Fprintln(os.Stderr, message)
	os.Exit(code)
}

func main() {
	args := os.Args[1:]
	switch {
	case len(args) == 1 && args[0] == "connected":
		if !sockets(func(_ uint64, state string) bool { return state == established }) {
			fail(1, "not connected")
		}
	case len(args) == 2 && args[0] == "listening":
		want, err := strconv.ParseUint(args[1], 10, 16)
		if err != nil {
			fail(2, usage)
		}
		if !sockets(func(port uint64, state string) bool { return state == listen && port == want }) {
			fail(1, "not listening on "+args[1])
		}
	case len(args) == 2 && args[0] == "reach":
		conn, err := net.DialTimeout("tcp", args[1], 5*time.Second)
		if err != nil {
			fail(1, err.Error())
		}
		conn.Close()
		fmt.Println("open")
	default:
		fail(2, usage)
	}
}
