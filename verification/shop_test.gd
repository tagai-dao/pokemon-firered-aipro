extends SceneTree

const Shop = preload("res://scripts/state/shop.gd")

class TestState:
	var money: int = 10000
	var bag: Dictionary = {}
	var market: Dictionary = {}

	func item_count(id: String) -> int:
		return int(bag.get(id, 0))

	func add_item(id: String, n: int = 1) -> void:
		bag[id] = item_count(id) + n

var failures: int = 0

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS: " + label)
	else:
		print("FAIL: " + label)
		failures += 1

func _initialize() -> void:
	check(Shop.price_at("master_ball", 1.0) == 0, "unpriced master ball costs zero")
	check(Shop.price_at("unknown_item", 1.0) == 0, "unknown item costs zero")
	check(Shop.price_at("poke_ball", 0.0) == 0, "zero rate costs zero")
	check(Shop.price_at("poke_ball", -1.0) == 0, "negative rate costs zero")
	check(Shop.price_at("poke_ball", 0.001) == 1, "tiny positive price clamps to one")
	check(Shop.price_at("potion", 0.5) == 150, "discounted potion price")
	check(Shop.price_at("potion", 1.25) == 375, "marked-up potion price")
	var state = TestState.new()
	check(not Shop.buy(state, "master_ball", 1), "master ball purchase rejected")
	check(state.money == 10000, "rejected purchase preserves money")
	check(state.item_count("master_ball") == 0, "rejected purchase adds no master ball")
	state = TestState.new()
	check(Shop.buy(state, "poke_ball", 10, 1.0), "ten poke balls purchased")
	check(state.money == 8000, "poke balls cost 2000")
	check(state.item_count("poke_ball") == 10 and state.item_count("premier_ball") == 1, "poke ball purchase includes premier ball bonus")
	state = TestState.new()
	check(Shop.buy(state, "lum_berry", 2, 1.25, "vermilion_berries", 7), "daily stock purchase succeeds at positive rate")
	check(state.money == 9250 and state.item_count("lum_berry") == 2, "daily stock purchase charges and adds items")
	check(Shop.stock_left(state, "vermilion_berries", "lum_berry", 7) == 0, "daily stock reaches zero")
	check(not Shop.buy(state, "lum_berry", 1, 1.25, "vermilion_berries", 7), "daily stock rejects excess purchase")
	check(state.money == 9250 and state.item_count("lum_berry") == 2, "stock rejection preserves money and inventory")
	print("RESULT: %s (%d failure(s))" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
