#include <SDL3/SDL.h>
#include <math.h>
#include <stdio.h>

// Input packets are signed steering force, vibration amplitude and period (ms).
// Short device-side durations also stop the motor if the game stops updating.
int main() {
    if (!SDL_Init(SDL_INIT_JOYSTICK | SDL_INIT_HAPTIC)) return 1;
    int count = 0;
    auto ids = SDL_GetJoysticks(&count);
    SDL_Joystick *wheel = nullptr;
    for (int i = 0; i < count && !wheel; ++i)
        if (SDL_GetJoystickTypeForID(ids[i]) == SDL_JOYSTICK_TYPE_WHEEL)
            wheel = SDL_OpenJoystick(ids[i]);
    SDL_free(ids);
    auto motor = wheel ? SDL_OpenHapticFromJoystick(wheel) : nullptr;
    if (!motor || !(SDL_GetHapticFeatures(motor) & SDL_HAPTIC_CONSTANT)) {
        SDL_Quit();
        return 2;
    }
    SDL_HapticEffect force{}, vibration{};
    force.type = SDL_HAPTIC_CONSTANT;
    force.constant.direction.type = SDL_HAPTIC_STEERING_AXIS;
    force.constant.length = 100;
    vibration.type = SDL_HAPTIC_SINE;
    vibration.periodic.direction = force.constant.direction;
    vibration.periodic.length = 100;
    vibration.periodic.period = 20;
    auto axis = SDL_CreateHapticEffect(motor, &force);
    auto buzz = (SDL_GetHapticFeatures(motor) & SDL_HAPTIC_SINE)
        ? SDL_CreateHapticEffect(motor, &vibration) : -1;
    float level, amplitude, period;
    while (axis >= 0 && scanf("%f %f %f", &level, &amplitude, &period) == 3) {
        if (!isfinite(level) || !isfinite(amplitude) || !isfinite(period)) break;
        force.constant.level = static_cast<Sint16>(32767 * SDL_clamp(level, -1.f, 1.f));
        if (!SDL_UpdateHapticEffect(motor, axis, &force) || !SDL_RunHapticEffect(motor, axis, 1)) break;
        if (buzz >= 0) {
            vibration.periodic.period = static_cast<Uint16>(SDL_clamp(period, 4.f, 100.f));
            vibration.periodic.magnitude = static_cast<Sint16>(32767 * SDL_clamp(amplitude, 0.f, .1f));
            SDL_UpdateHapticEffect(motor, buzz, &vibration);
            SDL_RunHapticEffect(motor, buzz, 1);
        }
    }
    SDL_StopHapticEffects(motor);
    SDL_CloseHaptic(motor);
    SDL_CloseJoystick(wheel);
    SDL_Quit();
    return axis < 0;
}
