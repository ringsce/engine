/**
 * serverlist.cpp  —  Valkyrie Server List Browser
 *
 * Builds with SDL2 (default) or SDL3 (-DUSE_SDL3).
 * SDL_ttf is optional; if absent (-DSL_NO_TTF) text is omitted gracefully.
 *
 * Opened on Numpad * (SDLK_KP_MULTIPLY).
 * Runs in its own detached thread so it never blocks the game loop.
 */

// ── SDL2 / SDL3 abstraction ──────────────────────────────────────────────────
#ifdef USE_SDL3
#  include <SDL3/SDL.h>
#  ifndef SL_NO_TTF
#    include <SDL3/SDL_ttf.h>
#  endif
   using SLRect  = SDL_FRect;
#  define SL_RENDER_COPY(r,t,s,d)  SDL_RenderTexture(r,t,s,d)
#  define SL_RENDER_FILL(r,rc)     SDL_RenderFillRect(r,rc)
#  define SL_RENDER_RECT(r,rc)     SDL_RenderRect(r,rc)
#  define SL_QUERY_TEX(t,w,h)      { float _w,_h; SDL_GetTextureSize(t,&_w,&_h); (w)=(int)_w; (h)=(int)_h; }
#else
#  include <SDL2/SDL.h>
#  ifndef SL_NO_TTF
#    include <SDL2/SDL_ttf.h>
#  endif
   using SLRect  = SDL_Rect;
#  define SL_RENDER_COPY(r,t,s,d)  SDL_RenderCopy(r,t,s,d)
#  define SL_RENDER_FILL(r,rc)     SDL_RenderFillRect(r,rc)
#  define SL_RENDER_RECT(r,rc)     SDL_RenderDrawRect(r,rc)
#  define SL_QUERY_TEX(t,w,h)      SDL_QueryTexture(t,nullptr,nullptr,&(w),&(h))
#endif

#include "serverlist.h"

#include <algorithm>
#include <atomic>
#include <cstdio>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

// ── Window geometry ───────────────────────────────────────────────────────────
static constexpr int SL_W        = 920;
static constexpr int SL_H        = 640;
static constexpr int SL_PAD      = 12;
static constexpr int SL_TITLE_H  = 48;
static constexpr int SL_TAB_H    = 42;
static constexpr int SL_HDR_H    = 36;
static constexpr int SL_ROW_H    = 34;
static constexpr int SL_DETAIL_H = 200;

// Column offsets (relative to left pad)
static constexpr int COL_NAME    =   0;
static constexpr int COL_MAP     = 250;
static constexpr int COL_MODE    = 400;
static constexpr int COL_PLAYERS = 555;
static constexpr int COL_PING    = 645;
static constexpr int COL_STATUS  = 720;

// ── Colour palette ────────────────────────────────────────────────────────────
static constexpr SDL_Color C_BG        { 10, 12, 20,255};
static constexpr SDL_Color C_PANEL     { 18, 22, 35,255};
static constexpr SDL_Color C_ROW       { 24, 30, 46,255};
static constexpr SDL_Color C_ROW_ALT   { 20, 26, 40,255};
static constexpr SDL_Color C_SEL       { 30, 80,140,255};
static constexpr SDL_Color C_TAB_ACT   { 20, 60,120,255};
static constexpr SDL_Color C_TAB_HOV   { 28, 40, 68,255};
static constexpr SDL_Color C_TAB_IDLE  { 15, 18, 30,255};
static constexpr SDL_Color C_ACCENT    { 50,150,255,255};
static constexpr SDL_Color C_GREEN     { 60,210, 90,255};
static constexpr SDL_Color C_YELLOW    {255,200, 50,255};
static constexpr SDL_Color C_RED       {220, 70, 60,255};
static constexpr SDL_Color C_TEXT      {210,218,235,255};
static constexpr SDL_Color C_DIM       {110,125,155,255};
static constexpr SDL_Color C_HEADER    {140,160,200,255};
static constexpr SDL_Color C_BORDER    { 38, 48, 80,255};
static constexpr SDL_Color C_DETAILBG  { 14, 18, 28,255};

// ── Shared state ──────────────────────────────────────────────────────────────
static std::mutex              g_mutex;
static std::vector<SL_Server>  g_servers;
static std::atomic<bool>       g_open{false};
static std::atomic<bool>       g_requestClose{false};

// ── Default demo servers (shown when no live data has been pushed) ─────────────
static std::vector<SL_Server> defaultServers() {
    return {
        {"Death Arena #1",      "Industrial Ruins", "Deathmatch",    28,32,31, 12, SL_Status::Online,
         "Ultra-fast 32-player deathmatch on a post-apocalyptic factory map.\n"
         "Weapon pickups every 30 s. Respawn: instant. Custom anti-lag netcode.\n"
         "Running 24/7. Weekly tournaments on Saturdays at 20:00 UTC."},
        {"Capture The Flag Pro","Neon Harbor",      "CTF",           14,16,16, 24, SL_Status::Online,
         "Competitive Capture-the-Flag with ELO matchmaking.\n"
         "5-minute rounds. Voice chat enabled. Stats tracked on our website.\n"
         "Ranked season resets every 3 months. Top 3 win in-game badges."},
        {"Sniper's Peak",       "Alpine Fortress",  "Sniper Only",    7,12,12,  8, SL_Status::Online,
         "Long-range precision only — shotguns and SMGs are disabled.\n"
         "Reduced movement speed for tactical play. Friendly-fire ON.\n"
         "Monthly leaderboard. Best shot of the month gets a Steam gift card."},
        {"Zombie Horde Night",  "Abandoned Mall",   "Co-op Survival", 0,24,24, 35, SL_Status::Queue,
         "Survive 20 waves of procedurally spawned zombies with up to 24 players.\n"
         "Progressive difficulty. Boss waves every 5 rounds.\n"
         "Server auto-starts when 6 players are ready. Queue now to join!"},
        {"1v1 Ladder EU",       "Skybox Duels",     "1 vs 1",         0, 2, 2, 18, SL_Status::Queue,
         "Private 1v1 skill ladder for European players.\n"
         "ELO-based matchmaking, ban/pick phase, map veto system.\n"
         "Currently queueing — estimated wait: < 2 minutes."},
        {"Battle Royale Island","Verdant Island",   "Battle Royale", 51,64,64,  0, SL_Status::Offline,
         "64-player Battle Royale with shrinking safe zone.\n"
         "Loot, craft, survive. Full audio & custom shader pack required.\n"
         "Server is offline for scheduled maintenance. Back online ~18:00 UTC."},
        {"Classic TDM Nostalgia","Urban Warfare",   "Team DM",        0,20,18,  0, SL_Status::Offline,
         "Old-school Team Deathmatch with classic rules and no killstreaks.\n"
         "Runs mods from 2008. Low ping recommended (< 80 ms).\n"
         "Offline — host is on vacation. Expected return: Friday."},
    };
}

// ── Font search ───────────────────────────────────────────────────────────────
#ifndef SL_NO_TTF
static const char* kFonts[] = {
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/TTF/DejaVuSans.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    "/usr/share/fonts/truetype/ubuntu/Ubuntu-R.ttf",
    "/usr/share/fonts/truetype/freefont/FreeSans.ttf",
    "/System/Library/Fonts/Helvetica.ttc",
    "/Library/Fonts/Arial.ttf",
    "C:/Windows/Fonts/arial.ttf",
    "C:/Windows/Fonts/segoeui.ttf",
    "font.ttf",
    nullptr
};
static const char* findFont() {
    for (int i = 0; kFonts[i]; ++i) {
        SDL_RWops* f = SDL_RWFromFile(kFonts[i], "rb");
        if (f) { SDL_RWclose(f); return kFonts[i]; }
    }
    return nullptr;
}

struct SL_Fonts {
    TTF_Font* lg = nullptr;   // 18 px — titles / tabs
    TTF_Font* md = nullptr;   // 14 px — table body
    TTF_Font* sm = nullptr;   // 12 px — captions
};
#endif // SL_NO_TTF

// ── Render helpers ────────────────────────────────────────────────────────────
static void slSetColor(SDL_Renderer* r, SDL_Color c) {
    SDL_SetRenderDrawColor(r, c.r, c.g, c.b, c.a);
}
static void slFill(SDL_Renderer* r, int x, int y, int w, int h, SDL_Color c) {
    slSetColor(r, c);
    SLRect rc{(float)x,(float)y,(float)w,(float)h};
    SL_RENDER_FILL(r, &rc);
}
static void slBorder(SDL_Renderer* r, int x, int y, int w, int h, SDL_Color c) {
    slSetColor(r, c);
    SLRect rc{(float)x,(float)y,(float)w,(float)h};
    SL_RENDER_RECT(r, &rc);
}

#ifndef SL_NO_TTF
static SDL_Texture* slMakeTex(SDL_Renderer* r, TTF_Font* f,
                               const std::string& t, SDL_Color c,
                               int* ow=nullptr, int* oh=nullptr)
{
    if (t.empty()) return nullptr;
    SDL_Surface* s = TTF_RenderUTF8_Blended(f, t.c_str(), c);
    if (!s) return nullptr;
    SDL_Texture* tex = SDL_CreateTextureFromSurface(r, s);
    SDL_FreeSurface(s);
    if (ow || oh) {
        int w=0, h=0;
        SL_QUERY_TEX(tex, w, h);
        if (ow) *ow = w;
        if (oh) *oh = h;
    }
    return tex;
}
static void slText(SDL_Renderer* r, TTF_Font* f,
                   const std::string& t, SDL_Color c,
                   int x, int y, int maxW=0, bool right=false)
{
    if (t.empty()) return;
    int tw=0, th=0;
    SDL_Texture* tex = slMakeTex(r, f, t, c, &tw, &th);
    if (!tex) return;
    if (maxW>0 && tw>maxW) tw=maxW;
    if (right) x -= tw;
    SLRect dst{(float)x,(float)y,(float)tw,(float)th};
    SL_RENDER_COPY(r, tex, nullptr, &dst);
    SDL_DestroyTexture(tex);
}
static int slMultiline(SDL_Renderer* r, TTF_Font* f,
                        const std::string& t, SDL_Color c,
                        int x, int y, int maxW)
{
    int lh = TTF_FontLineSkip(f);
    std::string line;
    int cy = y;
    for (char ch : t) {
        if (ch=='\n') { slText(r,f,line,c,x,cy,maxW); line.clear(); cy+=lh; }
        else line+=ch;
    }
    if (!line.empty()) { slText(r,f,line,c,x,cy,maxW); cy+=lh; }
    return cy-y;
}
#endif // SL_NO_TTF

// ── Helpers ───────────────────────────────────────────────────────────────────
static int countStatus(const std::vector<SL_Server>& srvs, SL_Status st) {
    return (int)std::count_if(srvs.begin(), srvs.end(),
        [st](const SL_Server& s){ return s.status==st; });
}
static std::vector<int> filterTab(const std::vector<SL_Server>& srvs, int tab) {
    SL_Status want = tab==0 ? SL_Status::Online :
                     tab==1 ? SL_Status::Queue  : SL_Status::Offline;
    std::vector<int> out;
    for (int i=0;i<(int)srvs.size();++i)
        if (srvs[i].status==want) out.push_back(i);
    return out;
}
static SDL_Color pingColor(int ping) {
    if (ping<0)   return C_DIM;
    if (ping<=30) return C_GREEN;
    if (ping<=80) return C_YELLOW;
    return C_RED;
}

// ── Main window loop (runs in its own thread) ─────────────────────────────────
static void runWindow() {
    // Take a local snapshot of server data
    std::vector<SL_Server> servers;
    {
        std::lock_guard<std::mutex> lk(g_mutex);
        servers = g_servers.empty() ? defaultServers() : g_servers;
    }

    // --- SDL init (sub-system only; main SDL_Init already done by engine) ---
    // We need video; it's safe to call SDL_InitSubSystem for an already-init'd flag.
    SDL_InitSubSystem(SDL_INIT_VIDEO);

#ifndef SL_NO_TTF
    TTF_Init();
    const char* fontPath = findFont();
    SL_Fonts fonts;
    if (fontPath) {
        fonts.lg = TTF_OpenFont(fontPath, 18);
        fonts.md = TTF_OpenFont(fontPath, 14);
        fonts.sm = TTF_OpenFont(fontPath, 12);
    }
    bool hasFonts = fonts.lg && fonts.md && fonts.sm;
#endif

    SDL_Window*   win = nullptr;
    SDL_Renderer* rnd = nullptr;

#ifdef USE_SDL3
    win = SDL_CreateWindow("Valkyrie — Server Browser", SL_W, SL_H,
                           SDL_WINDOW_RESIZABLE);
    if (!win) { SDL_Log("SL: CreateWindow: %s", SDL_GetError()); goto cleanup; }
    rnd = SDL_CreateRenderer(win, nullptr);
    if (!rnd) { SDL_Log("SL: CreateRenderer: %s", SDL_GetError()); goto cleanup; }
    SDL_SetRenderVSync(rnd, 1);
#else
    SDL_CreateWindowAndRenderer(SL_W, SL_H,
                                SDL_WINDOW_SHOWN | SDL_WINDOW_RESIZABLE,
                                &win, &rnd);
    if (!win || !rnd) { SDL_Log("SL: %s", SDL_GetError()); goto cleanup; }
    SDL_SetWindowTitle(win, "Valkyrie — Server Browser");
    SDL_RenderSetVSync(rnd, 1);
#endif

    SDL_SetRenderDrawBlendMode(rnd, SDL_BLENDMODE_BLEND);

    {
        // ── UI state ──────────────────────────────────────────────────────
        int   activeTab   = 0;
        int   selectedRow = -1;
        int   mouseX=0, mouseY=0;
        char  buf[128];

        while (!g_requestClose.load()) {
            // ── Events ────────────────────────────────────────────────────
            SDL_Event ev;
            while (SDL_PollEvent(&ev)) {
                if (ev.type == SDL_QUIT) { g_requestClose = true; break; }
                if (ev.type == SDL_KEYDOWN) {
                    if (ev.key.keysym.sym == SDLK_ESCAPE ||
                        ev.key.keysym.sym == SDLK_KP_MULTIPLY)
                    { g_requestClose = true; break; }
                    // Tab shortcuts: numpad 1/2/3
                    if (ev.key.keysym.sym == SDLK_KP_1) { activeTab=0; selectedRow=-1; }
                    if (ev.key.keysym.sym == SDLK_KP_2) { activeTab=1; selectedRow=-1; }
                    if (ev.key.keysym.sym == SDLK_KP_3) { activeTab=2; selectedRow=-1; }
                }
                if (ev.type == SDL_MOUSEMOTION) {
                    mouseX = ev.motion.x; mouseY = ev.motion.y;
                }
                if (ev.type == SDL_MOUSEBUTTONDOWN && ev.button.button==SDL_BUTTON_LEFT) {
                    int cx=ev.button.x, cy=ev.button.y;
                    // Tab bar click
                    if (cy>=SL_TITLE_H && cy<SL_TITLE_H+SL_TAB_H) {
                        int nt = cx / (SL_W/3);
                        if (nt!=activeTab) { activeTab=nt; selectedRow=-1; }
                    }
                    // Row click
                    int listTop = SL_TITLE_H+SL_TAB_H+1+SL_HDR_H+1;
                    if (cy>=listTop && cy<SL_H-SL_DETAIL_H) {
                        int row = (cy-listTop)/SL_ROW_H;
                        auto ids = filterTab(servers, activeTab);
                        if (row<(int)ids.size())
                            selectedRow = (selectedRow==row) ? -1 : row;
                    }
                }
            }
            if (g_requestClose) break;

            // Refresh server data if updated externally
            {
                std::lock_guard<std::mutex> lk(g_mutex);
                if (!g_servers.empty()) servers = g_servers;
            }

            // ── Draw ──────────────────────────────────────────────────────
            slFill(rnd, 0,0,SL_W,SL_H, C_BG);

            // Title bar
            slFill(rnd, 0,0,SL_W,SL_TITLE_H, C_PANEL);
            slFill(rnd, 0,SL_TITLE_H-1,SL_W,1, C_BORDER);
#ifndef SL_NO_TTF
            if (hasFonts) {
                slText(rnd, fonts.lg, "SERVER  BROWSER", C_ACCENT, SL_PAD*2, 14);
                snprintf(buf,sizeof(buf),"%d servers online",
                         countStatus(servers, SL_Status::Online));
                slText(rnd, fonts.md, buf, C_DIM, SL_W-200, 16);
            }
#endif

            // Tabs
            const char* tabLabel[] = {"Online","In Queue","Offline"};
            SL_Status   tabStat[]  = {SL_Status::Online,SL_Status::Queue,SL_Status::Offline};
            int tw = SL_W/3;
            for (int t=0;t<3;++t) {
                int tx = t*tw;
                bool hov = (mouseX>=tx && mouseX<tx+tw &&
                            mouseY>=SL_TITLE_H && mouseY<SL_TITLE_H+SL_TAB_H);
                SDL_Color bg = (t==activeTab) ? C_TAB_ACT : hov ? C_TAB_HOV : C_TAB_IDLE;
                slFill(rnd, tx, SL_TITLE_H, tw, SL_TAB_H, bg);
                if (t==activeTab) slFill(rnd, tx, SL_TITLE_H+SL_TAB_H-3, tw, 3, C_ACCENT);
#ifndef SL_NO_TTF
                if (hasFonts) {
                    int cnt = countStatus(servers, tabStat[t]);
                    snprintf(buf,sizeof(buf),"%s  (%d)",tabLabel[t],cnt);
                    SDL_Color lc = (t==activeTab) ? C_TEXT : C_DIM;
                    int lw=0,lh=0;
                    SDL_Texture* lt = slMakeTex(rnd,fonts.md,buf,lc,&lw,&lh);
                    if (lt) {
                        SLRect d{(float)(tx+(tw-lw)/2),(float)(SL_TITLE_H+(SL_TAB_H-lh)/2),
                                 (float)lw,(float)lh};
                        SL_RENDER_COPY(rnd,lt,nullptr,&d);
                        SDL_DestroyTexture(lt);
                    }
                }
#endif
                if (t<2) slFill(rnd, tx+tw-1, SL_TITLE_H, 1, SL_TAB_H, C_BORDER);
            }
            slFill(rnd, 0, SL_TITLE_H+SL_TAB_H, SL_W, 1, C_BORDER);

            // Column headers
            int hdrY = SL_TITLE_H+SL_TAB_H+1;
            slFill(rnd, 0, hdrY, SL_W, SL_HDR_H, C_PANEL);
#ifndef SL_NO_TTF
            if (hasFonts) {
                auto hdr = [&](const char* s, int x, bool ra=false){
                    slText(rnd,fonts.sm,s,C_HEADER,SL_PAD+x,hdrY+10,0,ra);
                };
                hdr("SERVER NAME", COL_NAME);
                hdr("MAP",         COL_MAP);
                hdr("MODE",        COL_MODE);
                hdr("PLAYERS",     COL_PLAYERS);
                hdr("PING",        COL_PING+30, true);
                hdr("STATUS",      COL_STATUS);
            }
#endif
            slFill(rnd, 0, hdrY+SL_HDR_H, SL_W, 1, C_BORDER);

            // Detail panel (bottom)
            int detailY = SL_H - SL_DETAIL_H;
            slFill(rnd, 0, detailY-1, SL_W, 1, C_BORDER);
            slFill(rnd, 0, detailY,   SL_W, SL_DETAIL_H, C_DETAILBG);

            auto indices = filterTab(servers, activeTab);
            const SL_Server* sel = nullptr;
            if (selectedRow>=0 && selectedRow<(int)indices.size())
                sel = &servers[indices[selectedRow]];

#ifndef SL_NO_TTF
            if (hasFonts && sel) {
                // Left — description
                int dpx=SL_PAD*2, dpy=detailY+SL_PAD;
                slText(rnd,fonts.lg,sel->name,C_TEXT,dpx,dpy);
                dpy+=26;
                std::string mm=sel->map+"  ·  "+sel->gameMode;
                slText(rnd,fonts.sm,mm,C_DIM,dpx,dpy);
                dpy+=20;
                slFill(rnd,dpx,dpy,420,1,C_BORDER);
                dpy+=8;
                slMultiline(rnd,fonts.sm,sel->description,C_TEXT,dpx,dpy,420);

                // Right — stats box
                int sbx=SL_W-260, sby=detailY+SL_PAD;
                slFill(rnd,sbx-SL_PAD,sby,240,SL_DETAIL_H-SL_PAD*2,C_PANEL);
                slBorder(rnd,sbx-SL_PAD,sby,240,SL_DETAIL_H-SL_PAD*2,C_BORDER);
                int sy=sby+12;
                auto stat=[&](const char* lbl,const std::string& val,SDL_Color vc){
                    slText(rnd,fonts.sm,lbl,C_DIM,sbx,sy);
                    slText(rnd,fonts.md,val,vc,   sbx,sy+14);
                    sy+=42;
                };
                snprintf(buf,sizeof(buf),"%d / %d",sel->players,sel->maxPlayers);
                stat("CURRENT PLAYERS",buf,
                     (sel->players==sel->maxPlayers)?C_RED:C_GREEN);
                snprintf(buf,sizeof(buf),"%d  (all-time record)",sel->peakPlayers);
                stat("MAX PLAYERS ONLINE",buf,C_YELLOW);
                if (sel->ping>=0) {
                    snprintf(buf,sizeof(buf),"%d ms",sel->ping);
                    stat("PING",buf,pingColor(sel->ping));
                } else {
                    stat("PING","—  server offline",C_DIM);
                }
                const char* ss = sel->status==SL_Status::Online  ? "● ONLINE"   :
                                  sel->status==SL_Status::Queue   ? "◌ IN QUEUE" : "✕ OFFLINE";
                SDL_Color sc   = sel->status==SL_Status::Online  ? C_GREEN :
                                  sel->status==SL_Status::Queue   ? C_YELLOW: C_RED;
                slText(rnd,fonts.md,ss,sc,sbx,sy);

            } else if (hasFonts && !sel) {
                slText(rnd,fonts.md,"Select a server to view details.",C_DIM,
                       SL_PAD*2, detailY+SL_DETAIL_H/2-8);
            }
#endif

            // Server rows
            int listTop = hdrY+SL_HDR_H+1;
            int maxRows = (SL_H-listTop-SL_DETAIL_H) / SL_ROW_H;
            for (int i=0;i<(int)indices.size()&&i<maxRows;++i) {
                const SL_Server& sv = servers[indices[i]];
                int ry = listTop + i*SL_ROW_H;
                bool hov = (mouseY>=ry && mouseY<ry+SL_ROW_H && mouseX>=0 && mouseX<SL_W);
                bool isSel = (i==selectedRow);
                SDL_Color rowBg = isSel ? C_SEL : hov ? C_TAB_HOV : (i%2==0)?C_ROW:C_ROW_ALT;
                slFill(rnd,0,ry,SL_W,SL_ROW_H,rowBg);
                if (isSel) slBorder(rnd,0,ry,SL_W,SL_ROW_H,C_ACCENT);

#ifndef SL_NO_TTF
                if (hasFonts) {
                    int ty = ry+(SL_ROW_H-15)/2;
                    slText(rnd,fonts.md,sv.name,    C_TEXT,SL_PAD+COL_NAME,   ty,190);
                    slText(rnd,fonts.sm,sv.map,     C_DIM, SL_PAD+COL_MAP,    ty+1,140);
                    slText(rnd,fonts.sm,sv.gameMode,C_DIM, SL_PAD+COL_MODE,   ty+1,145);

                    // Player bar
                    float fill=sv.maxPlayers>0?(float)sv.players/sv.maxPlayers:0.f;
                    SDL_Color fc=fill>=1.f?C_RED:fill>=0.7f?C_YELLOW:C_GREEN;
                    int bx=SL_PAD+COL_PLAYERS, by=ry+SL_ROW_H-6;
                    slFill(rnd,bx,by,80,3,C_BORDER);
                    slFill(rnd,bx,by,(int)(80*fill),3,fc);
                    snprintf(buf,sizeof(buf),"%d/%d",sv.players,sv.maxPlayers);
                    slText(rnd,fonts.sm,buf,fc,bx,ty+1,80);

                    // Ping
                    if (sv.ping>=0) {
                        snprintf(buf,sizeof(buf),"%d ms",sv.ping);
                        slText(rnd,fonts.sm,buf,pingColor(sv.ping),
                               SL_PAD+COL_PING+30,ty+1,0,true);
                    } else {
                        slText(rnd,fonts.sm,"—",C_DIM,SL_PAD+COL_PING,ty+1);
                    }

                    // Status badge
                    const char* bLabel; SDL_Color bc;
                    if      (sv.status==SL_Status::Online)  { bLabel="ONLINE";   bc=C_GREEN;  }
                    else if (sv.status==SL_Status::Queue)   { bLabel="IN QUEUE"; bc=C_YELLOW; }
                    else                                    { bLabel="OFFLINE";  bc=C_RED;    }
                    int bw=0,bh=0;
                    SDL_Texture* bt=slMakeTex(rnd,fonts.sm,bLabel,bc,&bw,&bh);
                    if (bt) {
                        int bdx=SL_PAD+COL_STATUS, bdy=ry+(SL_ROW_H-18)/2;
                        slFill(rnd,bdx-4,bdy-2,bw+8,bh+4,C_PANEL);
                        slBorder(rnd,bdx-4,bdy-2,bw+8,bh+4,bc);
                        SLRect d{(float)bdx,(float)bdy,(float)bw,(float)bh};
                        SL_RENDER_COPY(rnd,bt,nullptr,&d);
                        SDL_DestroyTexture(bt);
                    }
                }
#endif
                slFill(rnd,0,ry+SL_ROW_H-1,SL_W,1,C_BORDER);
            }

            SDL_RenderPresent(rnd);
            SDL_Delay(16);
        }
    }

cleanup:
#ifndef SL_NO_TTF
    if (fonts.lg) TTF_CloseFont(fonts.lg);
    if (fonts.md) TTF_CloseFont(fonts.md);
    if (fonts.sm) TTF_CloseFont(fonts.sm);
    TTF_Quit();
#endif
    if (rnd) SDL_DestroyRenderer(rnd);
    if (win) SDL_DestroyWindow(win);
    SDL_QuitSubSystem(SDL_INIT_VIDEO);

    g_open         = false;
    g_requestClose = false;
}

// ── Public API ────────────────────────────────────────────────────────────────
void ServerList_SetServers(const std::vector<SL_Server>& servers) {
    std::lock_guard<std::mutex> lk(g_mutex);
    g_servers = servers;
}

void ServerList_Open() {
    if (g_open.exchange(true)) return;   // already open
    g_requestClose = false;
    std::thread(runWindow).detach();
}

void ServerList_Close() {
    g_requestClose = true;
}

void ServerList_Toggle() {
    if (g_open.load()) ServerList_Close();
    else               ServerList_Open();
}

bool ServerList_IsOpen() {
    return g_open.load();
}