# LongCrest suspension GDExtension

The C++ kernel evaluates axial spring, asymmetric slow and fast damping, bump stop, and steering rack displacement. Godot's native Jolt solver handles the tire collision, rigid bodies and joint constraints.

Build with CMake, a C++ compiler, Python 3 (for the binding generator), and a local checkout of [godot-cpp godot-4.5-stable](https://github.com/godotengine/godot-cpp/tree/godot-4.5-stable).

```sh
cmake -S Native/Suspension -B /tmp/longcrest-suspension -DGODOT_CPP_DIR=/path/to/godot-cpp -DCMAKE_BUILD_TYPE=Release
cmake --build /tmp/longcrest-suspension --config Release
```

On Windows, use a Windows build directory and the same CMake options with your local godot-cpp path. The build generates the platform library and descriptor in `Native/Suspension/bin`. Open or restart Godot after building. With no platform build present, the S1 E2 uses equivalent GDScript force calculations and the same Jolt linkage.
