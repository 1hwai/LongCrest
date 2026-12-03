extends SceneTree

const Setup = preload("res://Assets/Vehicles/QuattroS1E2/Dynamics.tres")
const EngineModel = preload("res://Scripts/Vehicles/Dynamics/Engine.gd")
const Clutch = preload("res://Scripts/Vehicles/Dynamics/Clutch.gd")

func _initialize() -> void:
	var engine := EngineModel.new()
	var clutch := Clutch.new()
	var hz := 60 if "--60" in OS.get_cmdline_user_args() else 120
	var dt := 1.0 / hz
	engine.toggle()
	for i in 2 * hz:
		engine.accept_speed(engine.free_speed(Setup, 0.0, dt), Setup)
	var idle := engine.omega
	for i in 2 * hz:
		engine.accept_speed(engine.free_speed(Setup, 1.0, dt), Setup)
	var maximum := engine.omega
	var peak_transfer := 0.0
	for i in 2 * hz:
		var free := engine.free_speed(Setup, 0.0, dt)
		var transfer := clutch.solve(free, 0.0, 0.0, Setup, 1.0, dt)
		engine.accept_speed(free - transfer * dt / Setup.engine_inertia, Setup)
		peak_transfer = maxf(peak_transfer, transfer)
	print("D idle rad/s=",idle," unloaded rad/s=",maximum," peak clutch Nm=",peak_transfer," stalled=",not engine.running)
	quit(0 if absf(idle - Setup.idle_speed) < 4.0 and maximum > 0.95 * Setup.limit_speed and maximum <= Setup.limit_speed and not engine.running and peak_transfer <= Setup.clutch_capacity else 1)
