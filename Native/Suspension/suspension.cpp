#include <algorithm>
#include <cmath>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/vector3.hpp>

using namespace godot;

class LongCrestSuspensionKernel : public RefCounted {
	GDCLASS(LongCrestSuspensionKernel, RefCounted)

protected:
	static void _bind_methods() {
		ClassDB::bind_method(
			D_METHOD("forces", "travel", "rates", "fast", "bump_rate"),
			&LongCrestSuspensionKernel::forces);
		ClassDB::bind_method(
			D_METHOD("rack_travel", "ball", "outer", "inner", "kingpin", "angle"),
			&LongCrestSuspensionKernel::rack_travel);
	}

public:
	double rack_travel(Vector3 ball, Vector3 outer, Vector3 inner, Vector3 kingpin, double angle) const {
		const Vector3 rest = outer - inner;
		const Vector3 target = ball + (outer - ball).rotated(kingpin, angle) - inner;
		const double remaining = rest.length_squared() - target.y * target.y - target.z * target.z;
		return target.x - std::copysign(std::sqrt(std::max(0.0, remaining)), rest.x);
	}


	Vector3 forces(Vector3 travel, Vector3 rates, Vector3 fast, double bump_rate) const {
		const double compression = travel.x;
		const double speed = travel.y;
		const double spring = rates.x * std::max(0.0, compression);
		const double slow_damping = speed >= 0.0 ? rates.y : rates.z;
		const double fast_damping = speed >= 0.0 ? fast.y : fast.z;
		const double damper = slow_damping * speed + (speed >= 0.0 ? 1.0 : -1.0) *
			(fast_damping - slow_damping) * std::max(0.0, std::abs(speed) - fast.x);
		const double bump = bump_rate * std::max(0.0, compression - travel.z);
		return Vector3(spring, damper, bump);
	}
};

extern "C" GDExtensionBool GDE_EXPORT longcrest_suspension_init(
	GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr library,
	GDExtensionInitialization *initialization) {
	GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
	init.register_initializer([](ModuleInitializationLevel level) {
		if (level == MODULE_INITIALIZATION_LEVEL_SCENE) {
			ClassDB::register_class<LongCrestSuspensionKernel>();
		}
	});
	init.register_terminator([](ModuleInitializationLevel) {});
	init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
