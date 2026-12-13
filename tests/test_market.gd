extends RefCounted
## The Marsh Market demo: the game tools behind each keeper's answers, and a
## full loop across all three stalls (buy, take a job, forge, hand in).

var t: Object
var tree: SceneTree


func run(runner: Object) -> void:
	t = runner
	tree = runner as SceneTree
	var market: Control = load("res://demo/market/market_demo.tscn").instantiate()
	market.size = Vector2(1280, 800)
	tree.root.add_child(market)
	await tree.process_frame
	market.call("open_from_shell")
	t.check(market.get("current") == "mira", "the shell button opens the market at Mira's stall")
	for i in 60:
		await tree.process_frame
	var forge: Dictionary = market.call("_query", "get_forge", {})
	t.check(forge["keen_sword"]["label"] == "Missing materials", "the forge reports missing materials")
	t.check(market.call("_mutate", "craft", {"recipe": "keen_sword"}).has("error"), "forging without a sword fails")
	t.check(market.call("_mutate", "quest", {"id": "troll"}).get("title") == "Job taken", "Bram hands out the troll job")
	t.check(market.call("_mutate", "quest", {"id": "troll"}).get("error", "").contains("Keen Sword"), "the troll job asks for a keen sword")
	t.check(market.call("_mutate", "buy", {"item": "Iron Sword"}).get("item") == "Iron Sword", "Mira sells an Iron Sword")
	t.check(market.call("_mutate", "craft", {"recipe": "keen_sword"}).get("title") == "Forged!", "Tilda forges the sword")
	var bag: Dictionary = market.get("bag")
	t.check(bag.get("Keen Sword") == 1 and not bag.has("Iron Sword"), "forging turns the Iron Sword into a Keen Sword", str(bag))
	t.check(market.get("gold") == 150 - 90 - 20, "the sword and the forge cost gold", str(market.get("gold")))
	var board: Dictionary = market.call("_query", "get_quests", {})
	t.check(board["troll"]["ready"] and board["troll"]["button"] == "Hand it in", "the board knows the job can be handed in")
	t.check(market.call("_mutate", "quest", {"id": "troll"}).get("title") == "Quest complete", "handing in the sword completes the job")
	t.check(market.get("gold") == 40 + 150 and not (market.get("bag") as Dictionary).has("Keen Sword"), "the bounty is paid and the sword is gone")
	t.check(market.call("_mutate", "quest", {"id": "troll"}).has("error"), "a finished job cannot be handed in twice")
	t.check(market.call("_mutate", "quest", {"id": "nope"}).has("error"), "unknown jobs fail")
	t.check(market.call("_mutate", "steal", {}).has("error"), "unknown tools fail")
	market.call("talk_to", "bram")
	t.check(market.get("current") == "bram", "clicking another keeper switches the dialogue")
	for i in 30:
		await tree.process_frame
	market.call("leave")
	t.check(market.get("current") == "", "walking away closes the dialogue")
	tree.root.remove_child(market)
	market.free()
