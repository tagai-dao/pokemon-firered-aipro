extends SceneTree
## Two protocol peers, only local frames. Synthetic parties and disabled saves.
var failed:=0
var codec=load("res://scripts/net/net_codec.gd")

func _initialize()->void:
	call_deferred("_exercise")

func expect(ok:bool,label:String)->void:
	if not ok:
		print("FAILED ",label)
		failed+=1

func send(from,to)->void:
	while from.outbox:
		to.handle(codec.decode(codec.encode(from.outbox.pop_front())))

func _exercise()->void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	var game=root.get_node("Game")
	var battle=root.get_node("Battle")
	var debug=root.get_node("Debug")
	debug.no_trainers=true
	debug.no_encounters=true
	debug.auto_dialog=true
	var save=load("res://scripts/state/save_game.gd")
	save.enabled=false
	var apply=load("res://scripts/net/trade_apply.gd")
	var trade=load("res://scripts/net/trade_session.gd")
	var a=trade.new()
	var b=trade.new()
	var teams:=[]
	for name in ["Blastoise","Kadabra"]:
		game.state.reset_new_game()
		game.state.add_starter(name,42)
		game.state.player_name="QA"+name
		teams.append(apply.offer_dict(0))
	expect(a.offer(0,teams[0]) and b.offer(0,teams[1]),"offers")
	send(a,b)
	send(b,a)
	expect(a.accept() and b.accept(),"accept")
	send(a,b)
	send(b,a)
	a.decline()
	send(a,b)
	expect(not b.confirm(),"withdrawn")
	expect(a.accept() and b.accept(),"second acceptance")
	send(a,b)
	send(b,a)
	expect(a.confirm(),"first confirmation")
	send(a,b)
	expect(a.state!=trade.State.DONE and b.state!=trade.State.DONE,"waiting")
	expect(b.confirm(),"second confirmation")
	send(b,a)
	send(a,b)
	expect(a.state==trade.State.DONE and b.state==trade.State.DONE and not a.confirm(),"commit once")
	for j in 2:
		game.state.reset_new_game()
		game.state.add_starter(teams[j].species,42)
		var incoming:Dictionary=[a,b][j].their_mon
		var bad:=incoming.duplicate(true)
		bad.card_epoch=1
		expect(not apply.apply(0,bad).ok and game.party[0].species==teams[j].species,"protected card")
		var result:Dictionary=apply.apply(0,incoming)
		expect(result.ok and game.party.size()==1 and game.party[0].species==teams[1-j].species,"party swap")
		expect(game.party[0].ot_id==teams[1-j].ot_id and game.party[0].level==42,"trainer and level")
		if j==0:expect(result.evolve_into=="Alakazam","trade evolution")
	var scene=load("res://scenes/world/overworld.tscn")
	await root.get_node("Transitions").go_to("res://scenes/world/overworld.tscn","start",true)
	var wild=root.get_node("Encounters").spawn_creature({"species":"Pidgey","level":32},current_scene,game.get_player().global_position+Vector3.RIGHT)
	await battle.start_battle(wild)
	var proto=load("res://scripts/net/battle_proto.gd")
	var host=load("res://scripts/net/battle_host.gd").new()
	var guest=load("res://scripts/net/battle_guest.gd").new()
	guest._active=true
	var previous=wild.mode
	wild.mode=load("res://scripts/creature.gd").Mode.REMOTE
	for seq in 120:
		var axis:=Vector2.from_angle(float(seq)*.14)
		var input:Array=codec.decode_rt(codec.encode_rt([proto.RT_INPUT,seq,axis.x,axis.y,seq%2==0]))
		host._on_rt(input)
		host._on_rt([proto.RT_INPUT,seq-1,0.,0.,false])
		expect(host._last_seq==seq and wild.combat.remote_intent.move.is_equal_approx(axis),"ordered inputs")
		if seq%3==2:continue
		var snap:Array=[proto.RT_SNAP,seq,proto.snap_fighter(battle.partner,0),proto.snap_fighter(wild,1)]
		var wire:Array=codec.decode_rt(codec.encode_rt(snap))
		guest._on_rt(wire)
		var last:Dictionary=guest._snaps.back()
		expect(last.f0.species=="Blastoise" and last.f1.species=="Pidgey" and last.f1.pos==wild.global_position and last.f0.hp==battle.partner.hp,"combat snapshot")
	wild.mode=previous
	host.free()
	guest.free()
	battle.end_battle("fled")
	await preload("compact.gd").settle(self)
	expect(not save.enabled,"isolated")
	print("PAIR trades=2 inputs=120 snapshots=80 failures=",failed)
	quit(1 if failed else 0)
