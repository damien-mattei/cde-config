/* backdrops : lire et changer les fonds d ecran de TOUS les bureaux CDE, sans
 * redemarrer le gestionnaire de fenetres.
 *
 *   backdrops list                          wsN <TAB> titre <TAB> fond  (un par bureau)
 *   backdrops set [-t TYPE] wsN=CHEMIN ...  change le fond des bureaux cites
 *
 * TYPE : 0 mosaique (defaut), 1 centre, 2 adapte, 3 remplit l ecran.
 *
 * Comme la bibliotheque de CDE (DtWsmChangeBackdrop), on envoie des commandes a
 * dtwm par la propriete _DT_WM_REQUEST de sa fenetre : "f.goto_workspace wsN" et
 * "f.change_backdrop CHEMIN 0 TYPE". Le changement de fond ne vise que le bureau
 * courant : l outil passe d un bureau a l autre, puis revient au bureau de depart.
 *
 * Compilation :
 *   gcc -O -o ~/.dt/bin/backdrops ~/.dt/src/backdrops.c -I/usr/dt/include \
 *       -L/usr/dt/lib -Wl,-rpath,/usr/dt/lib -lDtSvc -ltt -lDtXinerama -lXm -lXt -lX11
 */
#include <X11/Xlib.h>
#include <X11/Xatom.h>
#include <Dt/Wsm.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static Display *d;
static Window root, wm;

static void pause_ms(int ms) {
    struct timespec t = { 0, ms * 1000000L };
    nanosleep(&t, NULL);
}

/* La fenetre de dtwm, indiquee par _MOTIF_WM_INFO (deuxieme valeur). */
static Window find_wm(void) {
    Atom a = XInternAtom(d, "_MOTIF_WM_INFO", True), type;
    int fmt; unsigned long n, after; unsigned char *p = NULL; Window w = None;
    if (a != None && XGetWindowProperty(d, root, a, 0, 2, False, a, &type, &fmt, &n, &after, &p) == Success
        && p && n >= 2) w = ((unsigned long *)p)[1];
    if (p) XFree(p);
    return w;
}

static void request(const char *cmd) {
    Atom req = XInternAtom(d, "_DT_WM_REQUEST", False);
    XChangeProperty(d, wm, req, XA_STRING, 8, PropModeReplace, (unsigned char *)cmd, strlen(cmd));
    XSync(d, False);
}

static int go_to(Atom ws, const char *name) {
    char cmd[64]; Atom cur = None;
    snprintf(cmd, sizeof cmd, "f.goto_workspace %s", name);
    request(cmd);
    for (int i = 0; i < 50; i++) {              /* attend dtwm (1 s au plus) */
        if (DtWsmGetCurrentWorkspace(d, root, &cur) == Success && cur == ws) return 1;
        pause_ms(20);
    }
    return 0;
}

static char *backdrop_of(Atom ws) {
    DtWsmWorkspaceInfo *wi = NULL;
    char *r = NULL;
    if (DtWsmGetWorkspaceInfo(d, root, ws, &wi) == Success && wi) {
        if (wi->backdropName) { char *a = XGetAtomName(d, wi->backdropName); r = strdup(a); XFree(a); }
        DtWsmFreeWorkspaceInfo(wi);
    }
    return r;
}

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "usage: %s list | set [-t TYPE] wsN=path ...\n", argv[0]); return 2; }
    d = XOpenDisplay(NULL);
    if (!d) { fprintf(stderr, "cannot open the X display\n"); return 1; }
    root = DefaultRootWindow(d);
    wm = find_wm();
    Atom *list = NULL; int n = 0; Atom start = None;
    if (wm == None || DtWsmGetWorkspaceList(d, root, &list, &n) != Success || n == 0) {
        fprintf(stderr, "dtwm not found (is the CDE workspace manager running?)\n"); return 1;
    }
    DtWsmGetCurrentWorkspace(d, root, &start);

    if (strcmp(argv[1], "list") == 0) {
        for (int i = 0; i < n; i++) {
            DtWsmWorkspaceInfo *wi = NULL;
            char *name = XGetAtomName(d, list[i]);
            char *bd = backdrop_of(list[i]);
            if (DtWsmGetWorkspaceInfo(d, root, list[i], &wi) == Success && wi) {
                printf("%s\t%s\t%s\n", name, wi->pchTitle ? wi->pchTitle : "", bd ? bd : "");
                DtWsmFreeWorkspaceInfo(wi);
            }
            XFree(name); free(bd);
        }
        return 0;
    }

    if (strcmp(argv[1], "set") != 0) { fprintf(stderr, "unknown command %s\n", argv[1]); return 2; }
    int a = 2, type = 0, rc = 0;
    if (a + 1 < argc && strcmp(argv[a], "-t") == 0) { type = atoi(argv[a + 1]); a += 2; }
    for (; a < argc; a++) {
        char *eq = strchr(argv[a], '=');
        if (!eq) { fprintf(stderr, "bad argument %s (expected wsN=path)\n", argv[a]); rc = 2; continue; }
        *eq = 0;
        Atom ws = XInternAtom(d, argv[a], True);
        int found = 0;
        for (int i = 0; i < n; i++) if (ws != None && list[i] == ws) found = 1;
        if (!found) { fprintf(stderr, "unknown workspace %s\n", argv[a]); rc = 1; continue; }
        if (!go_to(ws, argv[a])) { fprintf(stderr, "cannot switch to %s\n", argv[a]); rc = 1; continue; }
        char cmd[1200];
        snprintf(cmd, sizeof cmd, "f.change_backdrop %s 0 %d", eq + 1, type);
        request(cmd);
        for (int i = 0; i < 50; i++) {          /* attend que le fond soit pris en compte */
            char *b = backdrop_of(ws);
            int ok = b && strcmp(b, eq + 1) == 0;
            free(b);
            if (ok) break;
            pause_ms(20);
        }
    }
    if (start != None) {
        char *nm = XGetAtomName(d, start);
        go_to(start, nm);
        XFree(nm);
    }
    XSync(d, False);
    return rc;
}
