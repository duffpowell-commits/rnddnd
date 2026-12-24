extends RefCounted
## Sideways, either way up, even with the phone's auto-rotate off (Duff, Dec 22 2026: "This should be widescreen").
## The project's own setting only gets half of that: Godot 4.8 writes userLandscape (11) for it, which opens sideways but won't
## turn end for end while auto-rotate is off. sensorLandscape (6) does, and only the running app can ask for it.

const SENSOR_LANDSCAPE := 6                    # android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE


## True when the phone was asked. `runtime` is the engine's AndroidRuntime singleton; anywhere else there is none.
static func ask(runtime: Object) -> bool:
	if runtime == null:
		return false
	var app: Object = runtime.getActivity()
	if app == null:
		return false
	app.setRequestedOrientation(SENSOR_LANDSCAPE)
	return true
