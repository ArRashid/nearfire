class_name NetConfig
## Shared network constants. Bump PROTOCOL whenever an RPC or packet layout changes.

const PROTOCOL: int = 10
const GAME_PORT: int = 24570
const DISCOVERY_PORT: int = 24571
const DISCOVERY_MAGIC: String = "nearfire"

const MAX_PLAYERS: int = 8
## Extra connections, so a full lobby can still answer "lobby is full".
const SPARE_CONNECTIONS: int = 4
const MAX_NAME_LENGTH: int = 14

const JOIN_TIMEOUT: float = 6.0
const REGISTER_TIMEOUT: float = 5.0
const LOAD_TIMEOUT: float = 20.0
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
