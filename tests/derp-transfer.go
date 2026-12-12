// Run only in the disposable relay lab. Neither client has a direct path
// in this probe. Require an authenticated TLS connection and both payloads.
package main

import (
	"bytes"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"log"
	"net"
	"os"
	"time"

	"tailscale.com/derp"
	"tailscale.com/derp/derphttp"
	"tailscale.com/net/netmon"
	"tailscale.com/net/stun"
	"tailscale.com/types/key"
)

func check(err error) {
	if err != nil {
		log.Fatal(err)
	}
}

func client(pool *x509.CertPool) *derphttp.Client {
	c, err := derphttp.NewClient(key.NewNode(), "https://11.0.0.1:8443/derp", log.Printf, netmon.NewStatic())
	check(err)
	c.TLSConfig = &tls.Config{RootCAs: pool}
	for {
		m, err := c.Recv()
		check(err)
		if _, ok := m.(derp.ServerInfoMessage); ok {
			return c
		}
	}
}

func transfer(from, to *derphttp.Client) {
	b := make([]byte, 1024)
	rand.Read(b)
	check(from.Send(to.SelfPublicKey(), b))
	for {
		msg, err := to.Recv()
		check(err)
		if p, ok := msg.(derp.ReceivedPacket); ok {
			if p.Source != from.SelfPublicKey() || !bytes.Equal(p.Data, b) {
				log.Fatal("wrong packet")
			}
			return
		}
	}
}

func main() {
	conn, err := net.Dial("udp", "11.0.0.1:3478")
	check(err)
	defer conn.Close()
	check(conn.SetDeadline(time.Now().Add(time.Second)))
	tx := stun.NewTxID()
	_, err = conn.Write(stun.Request(tx))
	check(err)
	reply := make([]byte, 1024)
	n, err := conn.Read(reply)
	check(err)
	got, _, err := stun.ParseResponse(reply[:n])
	check(err)
	if got != tx {
		log.Fatal("wrong STUN transaction")
	}

	pem, err := os.ReadFile(os.Args[1])
	check(err)
	pool := x509.NewCertPool()
	if !pool.AppendCertsFromPEM(pem) {
		log.Fatal("certificate")
	}
	a, b := client(pool), client(pool)
	defer a.Close()
	defer b.Close()
	transfer(a, b)
	transfer(b, a)
}
