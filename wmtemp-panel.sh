#!/bin/sh
# wmtemp dans le Front Panel (controle WmTemp) : gris, fond rouge a partir de 98 degres.
# Lance par sessions/sessionetc, et relance par panel-applets-watch.sh apres une veille
# (wmtemp ne reprend pas ses mesures apres une mise en veille).
# -bw ("broken window manager fix") : sans lui, wmtemp dessine une fois puis ne se
# met plus a jour sous dtwm (affichage fige).
exec wmtemp -c /etc/sensors3.conf -i 2 -bw -lc rgb:FF/20/20 -ac 98 -as 98
