package handler

import (
	"context"
	"sync"
	"testing"
)

func TestWSClient_ConcurrentEnqueueAndClose(t *testing.T) {
	const (
		iterations    = 50
		senderCount   = 16
		closerCount   = 4
		enqueuePerGor = 40
	)

	for iter := 0; iter < iterations; iter++ {
		ctx, cancel := context.WithCancel(context.Background())
		client := &wsClient{
			send:   make(chan []byte, 4), // small buffer to exercise slow-client path as well
			ctx:    ctx,
			cancel: cancel,
		}

		// Drain some messages concurrently while other goroutines enqueue and close.
		doneDrain := make(chan struct{})
		go func() {
			defer close(doneDrain)
			for range client.send {
			}
		}()

		var startWG sync.WaitGroup
		startWG.Add(1)

		var workersWG sync.WaitGroup
		for s := 0; s < senderCount; s++ {
			workersWG.Add(1)
			go func(id int) {
				defer workersWG.Done()
				startWG.Wait()
				for i := 0; i < enqueuePerGor; i++ {
					client.enqueue(wsOutboundMessage{
						Type:   "state",
						Action: "concurrent_test",
					})
				}
			}(s)
		}

		for c := 0; c < closerCount; c++ {
			workersWG.Add(1)
			go func() {
				defer workersWG.Done()
				startWG.Wait()
				client.close()
			}()
		}

		startWG.Done()
		workersWG.Wait()
		client.close()
		<-doneDrain
	}
}

func TestWSClient_EnqueueAfterCloseIsNoOp(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	client := &wsClient{
		send:   make(chan []byte, 2),
		ctx:    ctx,
		cancel: cancel,
	}

	client.close()
	client.close() // idempotent
	client.enqueue(wsOutboundMessage{Type: "error", Error: "after close"})
}
