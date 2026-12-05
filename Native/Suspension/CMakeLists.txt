cmake_minimum_required(VERSION 3.20)
project(longcrest_suspension LANGUAGES CXX)

set(GODOT_CPP_DIR "" CACHE PATH "Path to godot-cpp (godot-4.5-stable)")
set(GODOTCPP_BUILD_PROFILE "${CMAKE_CURRENT_SOURCE_DIR}/profile.json" CACHE FILEPATH "")
add_subdirectory("${GODOT_CPP_DIR}" godot-cpp EXCLUDE_FROM_ALL)
add_library(longcrest_suspension SHARED suspension.cpp)
target_link_libraries(longcrest_suspension PRIVATE godot::cpp)
set_target_properties(longcrest_suspension PROPERTIES CXX_STANDARD 17)

set(output "${CMAKE_CURRENT_SOURCE_DIR}/bin")
add_custom_command(TARGET longcrest_suspension POST_BUILD
	COMMAND ${CMAKE_COMMAND} -E make_directory "${output}"
	COMMAND ${CMAKE_COMMAND} -E copy "$<TARGET_FILE:longcrest_suspension>" "${output}/$<TARGET_FILE_NAME:longcrest_suspension>"
	VERBATIM)
if(WIN32)
	set(platform windows)
elseif(CMAKE_SYSTEM_NAME STREQUAL "Linux")
	set(platform linux)
else()
	message(FATAL_ERROR "LongCrest targets Windows and Linux")
endif()
if(CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64|ARM64")
	set(architecture arm64)
else()
	set(architecture x86_64)
endif()
file(GENERATE OUTPUT "${output}/Suspension.gdextension" CONTENT
"[configuration]
entry_symbol = \"longcrest_suspension_init\"
compatibility_minimum = \"4.5\"
[libraries]
${platform}.${architecture} = \"res://Native/Suspension/bin/$<TARGET_FILE_NAME:longcrest_suspension>\"
")
