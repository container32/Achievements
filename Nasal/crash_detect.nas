var G = 9.80665;
var CHECK_INTERVAL = 0.1;

var _timer = nil;
var _g_exceeded = false;
var _max_positive_g = nil; # m/s^2
var _max_negative_g = nil; # m/s^2
var _initialized = false;

var is_airliner = func() {
    var airliner_prefixes = ["A320", "A330", "737", "777", "787", "MD-11", "MD-8"];
    var aircraftId = stats.getAircraftId();
    var items = split(".", aircraftId);
    var id = items[size(items) - 1];
    foreach (var prefix; airliner_prefixes) {
        if (id.starts_with(prefix)) {
            return true;
        }
    }

    var exclude = ["seaplane", "floats", "fixed-gear", "tail-hook", "helicopter", "airship",
                   "glider", "ga", "fighter", "bomber", "aerobatic", "ultralight"];
    foreach (var tag; exclude) {
        if (advancements.hasTag(tag)) {
            return false;
        }
    }
    if ((advancements.hasTag("jet") or advancements.hasTag("turboprop")) and
        (advancements.hasTag("passenger") or advancements.hasTag("cargo"))) {
        return true;
    }
    return false;
};

var check_g_force = func() {
    if (_g_exceeded) return;
    var g = -getprop("/accelerations/pilot/z-accel-fps_sec") * FT2M;
    if (g > _max_positive_g or g < _max_negative_g) {
        _g_exceeded = true;
        screen.log.write(
            sprintf("Achievements: airliner structural limit exceeded (%.2f g)", g / G));
    }
};

var isCrashed = func() {
    if (getprop("/sim/crashed") or
        getprop("/fdm/jsbsim/crash") or
        getprop("/fdm/jsbsim/systems/crashes/crashed") or
        getprop("/fdm/jsbsim/simulation/terminate") == 1 or
        (getprop("/fdm/jsbsim/wing-damage/left-wing") or 0) > 0 or
        (getprop("/fdm/jsbsim/wing-damage/right-wing") or 0) > 0 or
        getprop("/b707/crashed") or
        getprop("/fdm/jsbsim/systems/failures/shuttle-damaged") or
        getprop("/fdm/jsbsim/systems/failures/shuttle-destroyed") or
        getprop("/fdm/jsbsim/systems/failures/gear/gearstrut-nose-condition") == 0 or
        getprop("/fdm/jsbsim/systems/failures/gear/gearstrut-left-condition") == 0 or
        getprop("/fdm/jsbsim/systems/failures/gear/gearstrut-right-condition") == 0 or
        _g_exceeded) {
        return true;
    }
    
    # Loop through gear units [i]
    var gear_node = props.globals.getNode("/fdm/jsbsim/gear");
    if (gear_node == nil) return false; 
    foreach (var unit; gear_node.getChildren("unit")) {
        if (unit.getValue("broken")) return true;
    }
    
    return false;
};

var reset = func() {
    _g_exceeded = false;
};

var start = func() {
    if (!_initialized) {
        if (!is_airliner()) {
            return;
        }
        # Dedicated g force checker for airliners
        _max_positive_g = 3.75 * G; # 2.5 * 1.5
        _max_negative_g = -1.5 * G; # -1.0 * 1.5
        _initialized = true;
    }

    if (_timer != nil) {
        _timer.stop();
    }
    _timer = maketimer(CHECK_INTERVAL, check_g_force);
    _timer.simulatedTime = true;
    _timer.start();
};

var stop = func() {
    if (_timer != nil) {
        _timer.stop();
        _timer = nil;
    }
};
