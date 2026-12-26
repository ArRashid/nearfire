class_name WifiLink
## Keeps an Android phone on its Wi-Fi during a session. Without this, a phone whose Wi-Fi has no
## internet may move to mobile data in the middle of a match, where the others cannot be reached,
## and its Wi-Fi rests between packets. Does nothing on other systems.

## WifiManager.WIFI_MODE_FULL_LOW_LATENCY, from Android 10 on.
const LOW_LATENCY: int = 4
## WifiManager.WIFI_MODE_FULL_HIGH_PERF, for older ones.
const HIGH_PERFORMANCE: int = 3
const ANDROID_10: int = 29
## NetworkCapabilities.TRANSPORT_WIFI
const WIFI: int = 1

static var _lock: Variant
static var _bound: bool = false


## Call this before the sockets open: they stay on the network that was chosen then.
static func hold() -> void:
	var activity: Variant = _activity()
	if activity == null:
		return
	if _lock == null:
		_lock = _make_lock(activity)
	var manager: Variant = activity.getSystemService("connectivity")
	var network: Variant = _only_wifi(manager) if manager else null
	if network:
		_bound = manager.bindProcessToNetwork(network) == true
	JavaClassWrapper.get_exception() # Clears it. The game also works without all this.


## The update needs the internet, which may only be there on mobile data.
static func release() -> void:
	var activity: Variant = _activity()
	if activity == null:
		return
	if _lock:
		_lock.release()
		_lock = null
	if _bound:
		activity.getSystemService("connectivity").bindProcessToNetwork(null)
		_bound = false
	JavaClassWrapper.get_exception()


static func _activity() -> Variant:
	if not OS.has_feature("android"):
		return null
	var runtime: Object = Engine.get_singleton("AndroidRuntime")
	return runtime.getActivity() if runtime else null


static func _make_lock(activity: Variant) -> Variant:
	var manager: Variant = activity.getSystemService("wifi")
	if manager == null:
		return null
	var version: Variant = JavaClassWrapper.wrap("android.os.Build$VERSION")
	var mode: int = LOW_LATENCY if version and int(version.SDK_INT) >= ANDROID_10 else HIGH_PERFORMANCE
	var lock: Variant = manager.createWifiLock(mode, "nearfire")
	if lock:
		lock.setReferenceCounted(false)
		lock.acquire()
	return lock


## The Wi-Fi network, or null when this phone is also a hotspot or in a second network: tied to
## one, the game could not reach players in the other.
static func _only_wifi(manager: Variant) -> Variant:
	var found: Variant = null
	var own: PackedStringArray = []
	for network: Variant in manager.getAllNetworks():
		var abilities: Variant = manager.getNetworkCapabilities(network)
		var properties: Variant = manager.getLinkProperties(network)
		if abilities == null or properties == null:
			continue
		if abilities.hasTransport(WIFI):
			if found:
				return null
			found = network
		own.append(str(properties.getInterfaceName()))
	if found == null:
		return null
	# A hotspot is an interface with a home address that is not one of Android's own networks.
	for card: Dictionary in IP.get_local_interfaces():
		if not own.has(card["name"]) and Array(card["addresses"]).any(LanScanner.is_private_ipv4):
			return null
	return found
