#!/bin/sh
# Alarme sonore de temperature : un bip strident et une notification quand le
# processeur reste a 100 degres ou plus (sa limite : il se bride a 100, arret
# d urgence vers 105-110). Il faut 3 mesures de suite (6 s) pour eviter qu une
# pointe d une seconde ne sonne ; le bip se repete toutes les 30 s tant que ca
# dure, puis l alarme se rearme quand la temperature repasse sous 95 degres.
# L applet wmtemp passe au rouge plus tot, a 98 degres (voir sessions/sessionetc).
#
# Usage : temp-alarm.sh          surveille (lance par sessions/sessionetc)
#         temp-alarm.sh --test   joue une fois le bip et la notification
# Reglages : TEMP_ALARM_MAX=100 TEMP_ALARM_RESET=95 TEMP_ALARM_REPEAT=30 TEMP_ALARM_READS=3
#            TEMP_ALARM_BEEP=5 (duree du bip, en secondes)
. "$HOME/.dt/lang.sh"
MAX=${TEMP_ALARM_MAX:-100}
RESET=${TEMP_ALARM_RESET:-95}
REPEAT=${TEMP_ALARM_REPEAT:-30}
READS=${TEMP_ALARM_READS:-3}
BEEP=${TEMP_ALARM_BEEP:-5}

# Capteur du processeur : la puce coretemp (Intel), sinon k10temp (AMD)
for h in /sys/class/hwmon/hwmon*; do
    case $(cat "$h/name" 2>/dev/null) in coretemp|k10temp) sensor=$h/temp1_input; break ;; esac
done
idfile="${XDG_RUNTIME_DIR:-/tmp}/temp-alarm.id"

alarm() {   # $1 = temperature
    # Bip strident (comme l alarme batterie) : 2000 Hz, pendant $BEEP secondes
    timeout -k 0.75s "${BEEP}s" speaker-test --frequency 2000 --test sine >/dev/null 2>&1
    id=$(cat "$idfile" 2>/dev/null)
    notify-send -p ${id:+-r "$id"} -u critical -i dialog-warning \
        "$(msg "Processeur trop chaud : $1 °C" "CPU too hot: $1 °C")" \
        "$(msg "Réduis la charge ou aère la machine." "Reduce the load or ventilate the machine.")" \
        >"$idfile.new" 2>/dev/null && mv "$idfile.new" "$idfile"
}

if [ "$1" = --test ]; then alarm "$MAX"; exit 0; fi
[ -n "$sensor" ] || exit 0

armed=1; last=0; hot=0
while :; do
    t=$(( $(cat "$sensor" 2>/dev/null || echo 0) / 1000 ))
    now=$(date +%s)
    if [ "$t" -ge "$MAX" ]; then
        hot=$((hot + 1))
        if [ "$hot" -ge "$READS" ] && { [ "$armed" = 1 ] || [ $((now - last)) -ge "$REPEAT" ]; }; then
            alarm "$t"; armed=0; last=$now
        fi
    else
        hot=0
        [ "$t" -lt "$RESET" ] && armed=1
    fi
    sleep 2
done
