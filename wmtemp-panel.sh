#!/bin/sh
# wmtemp dans le Front Panel (controle WmTemp) : gris, fond rouge a partir de 98 degres.
# Lance par sessions/sessionetc, et relance par panel-applets-watch.sh apres une veille
# (wmtemp ne reprend pas ses mesures apres une mise en veille).
exec wmtemp -c /etc/sensors3.conf -i 2 -lc rgb:FF/20/20 -ac 98 -as 98
