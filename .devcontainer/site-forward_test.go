package main

import (
	"bytes"
	"fmt"
	"io"
	"net"
	"testing"
	"time"
)

func relayFixture(t *testing.T) (net.Conn, net.Conn, <-chan error) {
	t.Helper()
	client, local := net.Pipe()
	upstream, server := net.Pipe()
	for _, connection := range []net.Conn{client, local, upstream, server} {
		if err := connection.SetDeadline(time.Now().Add(5 * time.Second)); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { connection.Close() })
	}
	done := make(chan error, 1)
	go func() { done <- relay(local, upstream, upstream) }()
	return client, server, done
}

func TestRelayPreservesWordPressHostRedirectAndCookies(t *testing.T) {
	client, server, done := relayFixture(t)
	request := []byte("GET /wp-admin HTTP/1.1\r\nHost: localhost:42567\r\nConnection: close\r\n\r\n")
	response := []byte("HTTP/1.1 302 Found\r\nLocation: http://localhost:42567/wp-login.php\r\nSet-Cookie: wordpress_test_cookie=fixture; path=/\r\nContent-Length: 0\r\n\r\n")
	serverDone := make(chan error, 1)
	go func() {
		defer server.Close()
		received := make([]byte, len(request))
		if _, err := io.ReadFull(server, received); err != nil {
			serverDone <- err
			return
		}
		if !bytes.Equal(received, request) {
			serverDone <- fmt.Errorf("request was rewritten: %q", received)
			return
		}
		_, err := server.Write(response)
		serverDone <- err
	}()
	if _, err := client.Write(request); err != nil {
		t.Fatal(err)
	}
	received, err := io.ReadAll(client)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(received, response) {
		t.Fatalf("response was rewritten: %q", received)
	}
	if err := <-serverDone; err != nil {
		t.Fatal(err)
	}
	if err := <-done; err != nil {
		t.Fatal(err)
	}
}

func TestRelayKeepsUpgradedConnectionsBidirectional(t *testing.T) {
	client, server, done := relayFixture(t)
	upgrade := []byte("HTTP/1.1 101 Switching Protocols\r\nConnection: Upgrade\r\nUpgrade: websocket\r\n\r\n")
	payload := []byte{0x82, 0x04, 0x00, 0xff, 0x01, 0x02}
	serverDone := make(chan error, 1)
	go func() {
		defer server.Close()
		if _, err := server.Write(upgrade); err != nil {
			serverDone <- err
			return
		}
		received := make([]byte, len(payload))
		if _, err := io.ReadFull(server, received); err != nil {
			serverDone <- err
			return
		}
		if !bytes.Equal(received, payload) {
			serverDone <- fmt.Errorf("upgraded payload was rewritten: %v", received)
			return
		}
		_, err := server.Write(received)
		serverDone <- err
	}()
	response := make([]byte, len(upgrade))
	if _, err := io.ReadFull(client, response); err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(response, upgrade) {
		t.Fatal("upgrade response was rewritten")
	}
	if _, err := client.Write(payload); err != nil {
		t.Fatal(err)
	}
	echo := make([]byte, len(payload))
	if _, err := io.ReadFull(client, echo); err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(echo, payload) {
		t.Fatal("upgraded response was rewritten")
	}
	if err := <-serverDone; err != nil {
		t.Fatal(err)
	}
	if err := <-done; err != nil {
		t.Fatal(err)
	}
}
