class_name NetConfig
## Shared network constants. Bump PROTOCOL whenever an RPC or packet layout changes.

const PROTOCOL: int = 11
const GAME_PORT: int = 24570
const DISCOVERY_PORT: int = 24571
const DISCOVERY_MAGIC: String = "nearfire"

const MAX_PLAYERS: int = 8
## Extra connections, so a full lobby can still answer "lobby is full".
const SPARE_CONNECTIONS: int = 4
const MAX_NAME_LENGTH: int = 14

const JOIN_TIMEOUT: float = 6.0
const REGISTER_TIMEOUT: float = 5.0
## Slow phones need long for a big map.
const LOAD_TIMEOUT: float = 60.0
## A device may be silent this long before it is out: a call, another app, a gap in the Wi-Fi.
## ENet itself would give up after 5.
const PATIENCE: float = 60.0
## Milliseconds of silence after which lost messages are asked for again.
const GAP: int = 1000
## Far more than a match sends in PATIENCE.
const MAX_WAITING_EVENTS: int = 6000
const SNAPSHOT_INTERVAL: float = 1.0 / 30.0

## x, y, z, yaw, pitch, grounded, posture (see Fighter.posture)
const STATE_SIZE: int = 7
const MAX_ACTION_SIZE: int = 5

const BOT_NAMES: Array[String] = [
	"Bolt", "Rivet", "Copper", "Servo", "Gasket", "Piston", "Widget", "Sprocket",
]


## Names come from other devices: strip control characters and cap the length.
static func clean_name(raw: String) -> String:
	var text: String = raw.strip_escapes().strip_edges().left(MAX_NAME_LENGTH)
	return text if text else "Player"


static func is_valid_state(state: PackedFloat32Array) -> bool:
	if state.size() != STATE_SIZE:
		return false
	for value: float in state:
		if not is_finite(value) or absf(value) > 1000.0:
			return false
	return true
