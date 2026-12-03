#!/bin/sh
# Active ou desactive le mode presentation de xfce4-power-manager
# (pas de veille automatique ni d'extinction de l'ecran quand il est actif).
. "$HOME/.dt/lang.sh"
# dtwm gere les bulles comme des fenetres ordinaires (il ignore "toujours au-dessus") :
# apres le clic, le tiroir se ferme et la fenetre active repasse devant. On attend
# donc une seconde, puis on garde la bulle au premier plan pendant son affichage.
bubble() {   # $1 = titre, $2 = texte
    sleep 1
    notify-send -t 5000 -i video-display "$1" "$2"
    i=0
    while [ $i -lt 10 ]; do
        sleep 0.4
        for w in $(xdotool search --onlyvisible --class xfce4-notifyd 2>/dev/null); do
            xdotool windowraise "$w" 2>/dev/null
        done
        i=$((i + 1))
    done
}
p=/xfce4-power-manager/presentation-mode
if [ "$(xfconf-query -c xfce4-power-manager -p $p 2>/dev/null)" = true ]; then
    xfconf-query -c xfce4-power-manager -p $p -s false
    bubble "$(msg "Mode présentation désactivé" "Presentation mode off")" \
        "$(msg "La veille automatique et l'extinction de l'écran sont rétablies." "Automatic suspend and screen blanking are back.")"
else
    xfconf-query -c xfce4-power-manager -p $p -n -t bool -s true
    bubble "$(msg "Mode présentation activé" "Presentation mode on")" \
        "$(msg "Pas de veille automatique ni d'extinction de l'écran." "No automatic suspend, the screen stays on.")"
fi
