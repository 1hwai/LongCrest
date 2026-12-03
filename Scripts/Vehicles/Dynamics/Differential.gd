class_name DynamicsDifferential
extends RefCounted

var shares := PackedFloat32Array([0.25, 0.25, 0.25, 0.25])
var speed := 0.0
var inverse_inertia := 0.0


func configure(setup: VehicleSetup) -> void:
	var front := setup.front_share
	if setup.layout == VehicleSetup.Layout.FWD:
		front = 1.0
	elif setup.layout == VehicleSetup.Layout.RWD:
		front = 0.0
	shares = PackedFloat32Array([front * 0.5, front * 0.5, (1.0 - front) * 0.5, (1.0 - front) * 0.5])
	inverse_inertia = 0.0
	for i in shares.size():
		inverse_inertia += shares[i] * shares[i] / setup.wheel_inertia[i]


func sample(wheels: Array[DynamicsWheel]) -> void:
	speed = 0.0
	for i in wheels.size():
		speed += wheels[i].omega * shares[i]


func distribute(output_torque: float, wheels: Array[DynamicsWheel]) -> void:
	for i in wheels.size():
		wheels[i].drive_torque = output_torque * shares[i]
