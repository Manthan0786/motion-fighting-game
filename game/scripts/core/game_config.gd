extends Node
## Central tunables (avoid scattered magic numbers).

const UDP_PORT: int = 47777
const UDP_BIND_ADDRESS: String = "127.0.0.1"
const PROTOCOL_VERSION: int = 1

## Drop packets older than this (capture → receive), milliseconds.
var stale_threshold_ms: float = 500.0
## No valid packet for this long → tracking lost.
var tracker_timeout_ms: float = 1000.0

var debug_overlay_enabled: bool = true