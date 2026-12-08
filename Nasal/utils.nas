var writeFile = func(path, content, keep_old = false) {
    if (keep_old) {
        var p = os.path.new(path);
        if (p.exists()) {
            var old = os.path.new(path ~ ".old");
            if (old.exists()) {
                old.remove();
            }
            p.rename(old.realpath);
        }
    }

    var f = io.open(path, "w");
    io.write(f, content);
    io.close(f);
};

var isOnRunway = func(lat, lon){
    var info = geodinfo(lat, lon);
    if(info == nil or info[1] == nil) return false;
    foreach(name; info[1].names){
        if(name.starts_with("pa_")){
            if(contains(["pa_stopway", "pa_shoulder", "pa_tiedown"], name)){
                return false;
            }
            return true;
        }
    }
    return false;
};
var isOnTaxiway = func(lat, lon){
    var info = geodinfo(lat, lon);
    if(info == nil or info[1] == nil) return false;
    foreach(name; info[1].names){
        if(name == "pa_tiedown"){ # ID of taxiway is pa_tiedown
            return true;
        }
    }
    return false;
};

var isOnGround = func() {
    var alt = getprop("/position/altitude-agl-ft");
    if (alt < 0.0) return true;
    foreach(gear; props.getNode("/gear").getChildren("gear")){
        if(gear.getChild("wow").getValue()){
            return true;
        }
    }
    return false;
};
