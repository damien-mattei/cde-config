#!/bin/sh
# Alarme de batterie faible, sur trois criteres (le premier atteint declenche) :
#   - le pourcentage,
#   - le temps restant estime (charge restante / courant, lisse),
#   - la tension de la batterie (mesure directe, independante de la jauge).
# Une batterie usee fait parfois sauter la jauge d un coup (70 % -> 8 %) : on
# surveille toutes les 15 s, et on alerte tout de suite si le niveau s aggrave.
#
#   niveau 1 (attention) : < 30 %  ou  < 20 min  ou  < 13,4 V
#       -> son d Ubuntu joue 3 fois + notification, repetes chaque minute
#   niveau 2 (critique)  : < 10 %  ou  <  8 min  ou  < 12,8 V
#       -> bip strident + notification urgente, repetes chaque minute
# S arrete des que le secteur est branche. Les seuils de tension sont des
# estimations (batterie 4 elements, 15,4 V nominal) : ajuster d apres le journal
# ~/.local/state/battery-alarm.csv (heure, %, courant, tension, minutes).
#
# Usage : battery-alarm.sh            surveille (lance par sessions/sessionetc)
#         battery-alarm.sh --status   affiche les mesures et le niveau, sans bruit
#         battery-alarm.sh --test N   joue l alerte du niveau N (1 ou 2)
# Reglages : BAT_LOW BAT_CRIT (%), BAT_TLOW BAT_TCRIT (min), BAT_VLOW BAT_VCRIT (V),
#            BAT_PERIOD (s, 15), BAT_REPEAT (s, 60)
# (wmbattery -a ne marche plus : il ecrit dans /dev/audio, qui n existe plus.)
. "$HOME/.dt/lang.sh"

LOW=${BAT_LOW:-30};    CRIT=${BAT_CRIT:-10}
TLOW=${BAT_TLOW:-20};  TCRIT=${BAT_TCRIT:-8}
VLOW=${BAT_VLOW:-13.4}; VCRIT=${BAT_VCRIT:-12.8}
PERIOD=${BAT_PERIOD:-15}; REPEAT=${BAT_REPEAT:-60}

SOUND=/usr/share/sounds/Yaru/stereo/battery-low.oga
# Son de repli si le theme sonore d Ubuntu n est pas installe
[ -r "$SOUND" ] || SOUND=/usr/share/sounds/freedesktop/stereo/dialog-warning.oga
bat=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1)
[ -n "$bat" ] || exit 0
idfile="${XDG_RUNTIME_DIR:-/tmp}/battery-notify.id"
logdir="${XDG_STATE_HOME:-$HOME/.local/state}"; logfile="$logdir/battery-alarm.csv"

rd() { cat "$bat/$1" 2>/dev/null; }

# Lit la batterie : cap, st, volt (microvolts), now (charge ou energie restante),
# rate (courant ou puissance). Certains portables donnent charge_* (microAh),
# d autres energy_* (microWh) : le rapport now/rate donne des heures dans les deux cas.
read_battery() {
    cap=$(rd capacity); st=$(rd status); volt=$(rd voltage_now)
    now=$(rd charge_now);  [ -n "$now" ]  || now=$(rd energy_now)
    rate=$(rd current_now); [ -n "$rate" ] || rate=$(rd power_now)
    : "${cap:=100}" "${volt:=0}" "${now:=0}" "${rate:=0}"
    rate=${rate#-}                      # certains pilotes donnent un courant negatif
}

# Courant lisse (les creux et pics d une seconde faussent le temps restant)
smooth=0
smooth_rate() {
    if [ "$smooth" -eq 0 ]; then smooth=$rate; else smooth=$(( (3 * smooth + rate) / 4 )); fi
}

# Calcule tmin (minutes, -1 si inconnu), volts (ex. 14,0), level (0, 1 ou 2) et why
evaluate() {
    tmin=-1
    [ "$smooth" -gt 200000 ] && tmin=$(awk -v n="$now" -v r="$smooth" 'BEGIN{printf "%d", n*60/r}')
    volts=$(awk -v v="$volt" 'BEGIN{printf "%.1f", v/1000000}')
    level=0; why=
    lvl() {   # $1 = niveau, $2 = critere
        [ "$1" -gt "$level" ] && level=$1
        why="$why${why:+, }$2"
    }
    [ "$cap" -lt "$LOW" ]  && lvl 1 "$cap %"
    [ "$cap" -lt "$CRIT" ] && lvl 2 "$cap %"
    if [ "$tmin" -ge 0 ]; then
        [ "$tmin" -lt "$TLOW" ]  && lvl 1 "$tmin min"
        [ "$tmin" -lt "$TCRIT" ] && lvl 2 "$tmin min"
    fi
    if [ "$volt" -gt 0 ]; then
        awk -v v="$volt" -v t="$VLOW"  'BEGIN{exit !(v/1e6 < t)}' && lvl 1 "$volts V"
        awk -v v="$volt" -v t="$VCRIT" 'BEGIN{exit !(v/1e6 < t)}' && lvl 2 "$volts V"
    fi
}

play_low() { for i in 1 2 3; do pw-play "$SOUND" >/dev/null 2>&1 || paplay "$SOUND" >/dev/null 2>&1; done; }
play_crit() { timeout -k 0.75s 0.5s speaker-test --frequency 2000 --test sine >/dev/null 2>&1; }

alert() {   # $1 = niveau
    if [ "$1" -ge 2 ]; then urg=critical; play_crit; else urg=normal; play_low; fi
    detail="$cap % - $([ "$tmin" -ge 0 ] && echo "$tmin min" || echo "? min") - $volts V"
    id=$(cat "$idfile" 2>/dev/null)
    notify-send -p ${id:+-r "$id"} -u "$urg" -i battery-caution \
        "$(msg "Batterie faible : $cap %" "Low battery: $cap %")" \
        "$detail. $(msg "Branche le chargeur." "Plug in the charger.")" >"$idfile.new" 2>/dev/null \
        && mv "$idfile.new" "$idfile"
}

case "$1" in
    --status)
        read_battery; smooth=$rate; evaluate
        echo "etat=$st  charge=$cap %  temps restant=$( [ "$tmin" -ge 0 ] && echo "$tmin min" || echo inconnu)  tension=$volts V  courant=$((rate / 1000)) mA"
        echo "niveau=$level ($why)   seuils: $LOW/$CRIT %, $TLOW/$TCRIT min, $VLOW/$VCRIT V"
        exit 0 ;;
    --test)
        read_battery; smooth=$rate; evaluate
        alert "${2:-1}"; exit 0 ;;
esac

last_level=0; last=0; n=0
while :; do
    read_battery
    if [ "$st" = Discharging ]; then
        smooth_rate; evaluate
        n=$((n + 1))
        if [ $((n % 4)) -eq 1 ] && [ "$cap" -le 60 ]; then   # journal : une ligne par minute
            mkdir -p "$logdir"
            printf '%s,%s,%s,%s,%s\n' "$(date +%F_%T)" "$cap" "$((rate / 1000))" "$volts" "$tmin" >> "$logfile"
            [ $((n % 800)) -eq 1 ] && [ -f "$logfile" ] && tail -n 3000 "$logfile" > "$logfile.new" && mv "$logfile.new" "$logfile"
        fi
        now_s=$(date +%s)
        if [ "$level" -gt 0 ] && { [ "$level" -gt "$last_level" ] || [ $((now_s - last)) -ge "$REPEAT" ]; }; then
            alert "$level"; last=$now_s
        fi
        last_level=$level
    else
        smooth=0; last_level=0   # secteur branche : on reinitialise
    fi
    sleep "$PERIOD"
done
