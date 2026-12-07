package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"net"
	"os"
	"os/exec"
	"os/signal"
	"strconv"
	"strings"
	"sync"
	"syscall"
)

func main() {
	if err := run(); err != nil {
		log.Fatal(err)
	}
}

func run() error {
	container := flag.String("container", "", "running Linux profile container ID")
	port := flag.Int("port", 0, "site port to forward unchanged on host loopback")
	flag.Parse()
	if flag.NArg() != 0 || len(*container) != 64 || strings.Trim(*container, "0123456789abcdef") != "" || *port < 1024 || *port > 65535 {
		return errors.New("supply a full container ID and a site --port between 1024 and 65535")
	}
	check := exec.Command("docker", "exec", "--user", "65534:65534", *container, "sh", "-c", "command -v socat >/dev/null")
	check.Stderr = os.Stderr
	if err := check.Run(); err != nil {
		return fmt.Errorf("the running Linux profile needs socat for forwarding; rebuild the profile image: %w", err)
	}
	address := net.JoinHostPort("127.0.0.1", strconv.Itoa(*port))
	listener, err := net.Listen("tcp", address)
	if err != nil {
		return fmt.Errorf("bind %s (the original site port must be free on this host): %w", address, err)
	}
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	var connections sync.WaitGroup
	defer func() {
		cancel()
		listener.Close()
		connections.Wait()
	}()
	go func() {
		<-ctx.Done()
		listener.Close()
	}()
	log.Printf("Forwarding http://localhost:%d/ into the Linux worker. Loopback only; Ctrl-C stops forwarding, not the site.", *port)
	for {
		client, err := listener.Accept()
		if err != nil {
			if ctx.Err() != nil {
				return nil
			}
			return fmt.Errorf("accept local connection: %w", err)
		}
		connections.Add(1)
		go func() {
			defer connections.Done()
			if err := forward(ctx, client, *container, *port); err != nil && ctx.Err() == nil {
				log.Printf("Site forwarding failed: %v", err)
			}
		}()
	}
}

func forward(ctx context.Context, client net.Conn, container string, port int) error {
	defer client.Close()
	command := exec.CommandContext(ctx, "docker", "exec", "-i", "--user", "65534:65534", container,
		"socat", "-", "TCP:127.0.0.1:"+strconv.Itoa(port)+",connect-timeout=60")
	command.Stderr = os.Stderr
	input, err := command.StdinPipe()
	if err != nil {
		return err
	}
	defer input.Close()
	output, err := command.StdoutPipe()
	if err != nil {
		return err
	}
	defer output.Close()
	if err := command.Start(); err != nil {
		return err
	}
	relayErr := relay(client, input, output)
	return errors.Join(relayErr, command.Wait())
}

func relay(client net.Conn, input io.WriteCloser, output io.Reader) error {
	done := make(chan error, 1)
	go func() {
		_, err := io.Copy(input, client)
		input.Close()
		done <- err
	}()
	_, outputErr := io.Copy(client, output)
	client.Close()
	inputErr := <-done
	return errors.Join(streamError(inputErr), streamError(outputErr))
}

func streamError(err error) error {
	if errors.Is(err, net.ErrClosed) || errors.Is(err, os.ErrClosed) || errors.Is(err, io.ErrClosedPipe) {
		return nil
	}
	return err
}
