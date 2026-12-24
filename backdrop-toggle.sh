#!/bin/sh
# Bouton "Backdrop Toggle" (tiroir Style) : bascule tous les bureaux entre un fond
# special (par defaut le dessin Tux Paint) et les fonds habituels de chaque bureau.
# Les fonds habituels sont gardes dans ~/.local/state/cde-backdrops-before.txt
# (une ligne "wsN <TAB> fond") au moment ou on passe au fond special.
. "$HOME/.dt/lang.sh"
ALT=${BACKDROP_ALT:-$HOME/.dt/backdrops/TuxPaintMaison.pm}
BIN=$HOME/.dt/bin/backdrops
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/cde-backdrops-before.txt

[ -x "$BIN" ] || { notify-send -i dialog-error "Backdrop" "$(msg "Outil manquant : $BIN" "Missing tool: $BIN")"; exit 1; }
[ -f "$ALT" ] || { notify-send -i dialog-error "Backdrop" "$(msg "Image introuvable : $ALT" "Image not found: $ALT")"; exit 1; }

# Nom de fond (ex. Emblem) ou chemin -> chemin complet du fichier .pm / .bm
resolve() {
    case $1 in /*) printf '%s' "$1"; return ;; esac
    for dir in "$HOME/.dt/backdrops" /usr/dt/backdrops; do
        for ext in pm bm; do
            [ -f "$dir/$1.$ext" ] && { printf '%s' "$dir/$1.$ext"; return; }
        done
    done
    printf '%s' "$1"
}

# Fonds actuels, ramenes a des chemins complets (un nom court ou un chemin)
current=$("$BIN" list | awk -F'\t' '{print $3}' | while read -r b; do resolve "$b"; echo; done | sort -u)
if [ "$current" = "$ALT" ]; then
    # Retour aux fonds habituels
    [ -s "$STATE" ] || { notify-send -i dialog-error "Backdrop" "$(msg "Aucun fond habituel enregistré : $STATE" "No saved backdrops: $STATE")"; exit 1; }
    set --
    while IFS="$(printf '\t')" read -r ws bd; do
        [ -n "$ws" ] && [ -n "$bd" ] && set -- "$@" "$ws=$(resolve "$bd")"
    done < "$STATE"
    "$BIN" set "$@"
    notify-send -i preferences-desktop-wallpaper "$(msg "Fonds d'écran habituels" "Usual backdrops")" \
        "$(msg "Chaque bureau retrouve son fond." "Each workspace has its own backdrop again.")"
else
    # Passage au fond special : on garde d'abord les fonds actuels
    # Un bureau qui montre deja le fond special garde son ancien fond enregistre.
    mkdir -p "$(dirname "$STATE")"
    touch "$STATE"
    "$BIN" list | while IFS="$(printf '\t')" read -r ws _ bd; do
        if [ "$(resolve "$bd")" = "$ALT" ]; then
            old=$(awk -F'\t' -v w="$ws" '$1==w{print $2}' "$STATE")
            [ -n "$old" ] && bd=$old
        fi
        printf '%s\t%s\n' "$ws" "$bd"
    done > "$STATE.new" && mv "$STATE.new" "$STATE"
    set --
    for ws in $("$BIN" list | awk -F'\t' '{print $1}'); do set -- "$@" "$ws=$ALT"; done
    "$BIN" set "$@"
    notify-send -i preferences-desktop-wallpaper "$(msg "Fond d'écran spécial" "Special backdrop")" \
        "$(msg "Tous les bureaux : $(basename "$ALT" .pm)." "All workspaces: $(basename "$ALT" .pm).")"
fi
