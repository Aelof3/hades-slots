extends Node
## Tips for the developer, bought through the App Store: a drink at a time, each a consumable
## that can be bought again and again. Only on iOS, where the IOSInAppPurchase plugin (on the
## platform/ios branch only) talks to StoreKit and finishes each verified purchase itself; anywhere
## else `available` stays false and the main menu has no tip button. `--tipjar` fakes a store
## (prices, a purchase a moment after asking) for dev runs. Taken from The Tide Provides and
## All the Luck in the World.

signal prices_changed
signal thanked(id: String)
signal failed(message: String)

const DRINKS := [
	{"id": "com.aelof3.gamblingbelowrockbottom.tip.sweettea", "name": "Sweet Tea", "cups": 1, "blurb": "A tall glass on the porch.", "price": "$0.99"},
	{"id": "com.aelof3.gamblingbelowrockbottom.tip.redbull", "name": "Redbull", "cups": 2, "blurb": "For one more late night of fixing bugs.", "price": "$4.99"},
	{"id": "com.aelof3.gamblingbelowrockbottom.tip.stronger", "name": "Something stronger", "cups": 3, "blurb": "For when the bugs fight back.", "price": "$9.99"},
]
const STORE := "IOSInAppPurchase"
const MOCK_DELAY := 1.0
const PRICES_RETRY := 30.0     # seconds before asking the store for prices again after it failed

var available := false
var busy := false              # a purchase is being made; one at a time
var prices := {}               # product id -> the store's price, in the player's own currency
var _store: Object
var _mock := false


func _ready() -> void:
	if "--tipjar" in OS.get_cmdline_user_args():
		_mock = true
		available = true
		return
	available = Engine.has_singleton(STORE)


## Talks to the store only once the tip jar is first opened: on the iPad, the plugin starting up
## with the game left touch dead (All the Luck in the World).
func open_store() -> void:
	if _mock or _store or not available:
		return
	_store = Engine.get_singleton(STORE)
	# The plugin answers from StoreKit's own threads: deferred, the answers are handled on the
	# main thread between frames.
	_store.response.connect(_on_response, CONNECT_DEFERRED)
	_store.request("startUpdateTask", {})                    # purchases approved later (Ask to Buy)
	_store.request("proceedUnfinishedTransactions", {})      # any the game was closed in the middle of
	_fetch()


## The store's own price for a drink, or the US one until the store has answered.
func price(id: String) -> String:
	if prices.has(id):
		return prices[id]
	for d: Dictionary in DRINKS:
		if d.id == id:
			return d.price
	return ""


func drinks() -> int:
	return int(Persist.settings.get("drinks", 0))


func buy(id: String) -> void:
	if busy or not available:
		return
	busy = true
	if _mock:
		await get_tree().create_timer(MOCK_DELAY).timeout
		_thank(id)
		return
	if _store.request("purchase", {"productID": id}) != 0:
		_fail("The App Store couldn't take that just now. Nothing was charged.")


func _fetch() -> void:
	_store.request("products", {"productIDs": DRINKS.map(func(d: Dictionary) -> String: return d.id)})


func _on_response(what: String, data: Dictionary) -> void:
	match what:
		"products":
			if data.get("result") == "success":
				for p: Dictionary in data.get("products", []):
					prices[str(p.get("id"))] = str(p.get("displayPrice"))
				prices_changed.emit()
			else:
				get_tree().create_timer(PRICES_RETRY).timeout.connect(_fetch)
		"purchase":
			match str(data.get("result")):
				"success":
					_thank(str(data.get("productID", "")))
				"userCancelled":
					_fail("")     # changed their mind: nothing to say
				"pending":
					_fail("Waiting for it to be approved. Thank you!")
				_:
					_fail("The App Store couldn't take that just now. Nothing was charged.")


func _fail(message: String) -> void:
	busy = false
	failed.emit(message)


func _thank(id: String) -> void:
	busy = false
	Persist.settings["drinks"] = drinks() + 1
	Persist.save_settings()
	thanked.emit(id)
