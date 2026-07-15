package config

import "time"

const (
	DURATION_BETWEEN_HEARTBEAT = 25 * time.Second
	DURATION_RETRY_TIMEOUT     = 2 * time.Minute
	DURATION_BETWEEN_RETRY     = 10 * time.Second
)
