/**
 * ServerList — SDL2 / SDL3 Server Browser
 *
 * Compile with SDL2 (default):
 *   cmake -DUSE_SDL3=OFF ..
 *
 * Compile with SDL3:
 *   cmake -DUSE_SDL3=ON ..
 *
 * Features
 *   • Three tabs  : Online | In Queue | Offline
 *   • Server rows : name, map, game-mode, current/max players, ping
 *   • Detail pane : full description, record for "max players online"
 *   • Click a row to select it and read the description
 */

// ─── SDL2 / SDL3 abstraction ─────────────────────────────────────────────────
#ifdef USE_SDL3
#  include <SDL3/SDL.h>
#  include <SDL3/SDL_ttf.h>
   using SDLRect  = SDL_FRect;
   using SDLPoint = SDL_FPoint;
#  define MY_RENDER_COPY(r,t,s,d)  SDL_RenderTexture(r, t, s, d)
#  define MY_RENDER_RECT(r,rc)     SDL_RenderRect(r, rc)
#  define MY_RENDER_FILL(r,rc)     SDL_RenderFillRect(r, rc)
#  define MY_QUERY_TEX(t,f,a,w,h) { float fw,fh; SDL_GetTextureSize(t,&fw,&fh); *(w)=(int)fw; *(h)=(int)fh; }
#  define MY_INIT(flags)            SDL_Init(flags)
#  define MY_QUIT()                 SDL_Quit()
#else
#  include <SDL2/SDL.h>
#  include <SDL2/SDL_ttf.h>
   using SDLRect  = SDL_Rect;
   using SDLPoint = SDL_Point;
#  define MY_RENDER_COPY(r,t,s,d)  SDL_RenderCopy(r, t, s, d)
#  define MY_RENDER_RECT(r,rc)     SDL_RenderDrawRect(r, rc)
#  define MY_RENDER_FILL(r,rc)     SDL_RenderFillRect(r, rc)
#  define MY_QUERY_TEX(t,f,a,w,h)  SDL_QueryTexture(t, f, a, w, h)
#  define MY_INIT(flags)           (SDL_Init(flags) == 0)
#  define MY_QUIT()                 SDL_Quit()
#endif

#include <algorithm>
#include <array>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

// ─── Colour palette ──────────────────────────────────────────────────────────
static constexpr SDL_Color C_BG         { 10,  12,  20, 255};
static constexpr SDL_Color C_PANEL      { 18,  22,  35, 255};
static constexpr SDL_Color C_ROW        { 24,  30,  46, 255};
static constexpr SDL_Color C_ROW_ALT    { 20,  26,  40, 255};
static constexpr SDL_Color C_SEL        { 30,  80, 140, 255};
static constexpr SDL_Color C_TAB_ACTIVE { 20,  60, 120, 255};
static constexpr SDL_Color C_TAB_HOVER  { 28,  40,  68, 255};
static constexpr SDL_Color C_TAB_IDLE   { 15,  18,  30, 255};
static constexpr SDL_Color C_ACCENT     { 50, 150, 255, 255};
static constexpr SDL_Color C_GREEN      { 60, 210,  90, 255};
static constexpr SDL_Color C_YELLOW     {255, 200,  50, 255};
static constexpr SDL_Color C_RED        {220,  70,  60, 255};
static constexpr SDL_Color C_TEXT       {210, 218, 235, 255};
static constexpr SDL_Color C_DIM        {110, 125, 155, 255};
static constexpr SDL_Color C_HEADER     {140, 160, 200, 255};
static constexpr SDL_Color C_BORDER     { 38,  48,  80, 255};
static constexpr SDL_Color C_DETAIL_BG  { 14,  18,  28, 255};

// ─── Data model ──────────────────────────────────────────────────────────────
enum class Status { Online, Queue, Offline };

struct Server {
    std::string name;
    std::string map;
    std::string gameMode;
    int         players;
    int         maxPlayers;
    int         peakPlayers;   // record max players ever online
    int         ping;          // ms  (-1 = offline)
    Status      status;
    std::string description;
};

static std::vector<Server> g_servers = {
    {
        "Death Arena #1", "Industrial Ruins", "Deathmatch",
        28, 32, 31, 12, Status::Online,
        "Ultra-fast 32-player deathmatch on a post-apocalyptic factory map.\n"
        "Weapon pickups every 30 s. Respawn: instant. Custom antilag netcode.\n"
        "Running 24/7. Weekly tournaments on Saturdays at 20:00 UTC."
    },
    {
        "Capture The Flag Pro", "Neon Harbor", "CTF",
        14, 16, 16, 24, Status::Online,
        "Competitive Capture-the-Flag with ELO matchmaking.\n"
        "5-minute rounds. Voice chat enabled. Stats tracked on our website.\n"
        "Ranked season resets every 3 months. Top 3 win in-game badges."
    },
    {
        "Sniper's Peak", "Alpine Fortress", "Sniper Only",
        7, 12, 12, 8, Status::Online,
        "Long-range precision only — shotguns and SMGs are disabled.\n"
        "Reduced movement speed for tactical play. Friendly-fire ON.\n"
        "Monthly leaderboard. Best shot of the month gets a Steam gift card."
    },
    {
        "Zombie Horde Night", "Abandoned Mall", "Co-op Survival",
        0, 24, 24, 35, Status::Queue,
        "Survive 20 waves of procedurally spawned zombies with up to 24 players.\n"
        "Progressive difficulty. Boss waves every 5 rounds.\n"
        "Server auto-starts when 6 players are ready. Queue now to join!"
    },
    {
        "1v1 Ladder EU", "Skybox Duels", "1 vs 1",
        0, 2, 2, 18, Status::Queue,
        "Private 1v1 skill ladder for European players.\n"
        "ELO-based matchmaking, ban/pick phase, map veto system.\n"
        "Currently queueing — estimated wait: < 2 minutes."
    },
    {
        "Battle Royale Island", "Verdant Island", "Battle Royale",
        51, 64, 64, 0, Status::Offline,
        "64-player Battle Royale with shrinking safe zone.\n"
        "Loot, craft, survive. Full audio & custom shader pack required.\n"
        "Server is offline for scheduled maintenance. Back online ~18:00 UTC."
    },
    {
        "Classic TDM Nostalgia", "Urban Warfare", "Team Deathmatch",
        0, 20, 18, 0, Status::Offline,
        "Old-school Team Deathmatch with classic rules and no killstreaks.\n"
        "Runs mods from 2008. Low ping recommended (< 80 ms).\n"
        "Offline — host is on vacation. Expected return: Friday."
    },
};

// ─── Utility ─────────────────────────────────────────────────────────────────
static void setColor(SDL_Renderer* r, SDL_Color c) {
    SDL_SetRenderDrawColor(r, c.r, c.g, c.b, c.a);
}

static void fillRect(SDL_Renderer* r, int x, int y, int w, int h, SDL_Color c) {
    setColor(r, c);
    SDLRect rc{x, y, w, h};
    MY_RENDER_FILL(r, &rc);
}

static void drawBorder(SDL_Renderer* r, int x, int y, int w, int h, SDL_Color c, int thickness = 1) {
    setColor(r, c);
    for (int i = 0; i < thickness; ++i) {
        SDLRect rc{x+i, y+i, w-2*i, h-2*i};
        MY_RENDER_RECT(r, &rc);
    }
}

// ─── Font/text helpers ────────────────────────────────────────────────────────
struct FontSet {
    TTF_Font* large = nullptr;  // 20px — titles/tabs
    TTF_Font* med   = nullptr;  // 15px — table body
    TTF_Font* small = nullptr;  // 12px — captions/ping
};

static SDL_Texture* makeText(SDL_Renderer* r, TTF_Font* f,
                             const std::string& txt, SDL_Color c,
                             int* outW = nullptr, int* outH = nullptr)
{
    if (txt.empty()) return nullptr;
    SDL_Surface* surf = TTF_RenderUTF8_Blended(f, txt.c_str(), c);
    if (!surf) return nullptr;
    SDL_Texture* tex = SDL_CreateTextureFromSurface(r, surf);
    SDL_FreeSurface(surf);
    if (outW || outH) {
        int w = 0, h = 0;
        MY_QUERY_TEX(tex, nullptr, nullptr, &w, &h);
        if (outW) *outW = w;
        if (outH) *outH = h;
    }
    return tex;
}

static void drawText(SDL_Renderer* r, TTF_Font* f,
                     const std::string& txt, SDL_Color c,
                     int x, int y,
                     int maxW = 0,                  // 0 = no clip
                     bool right = false)
{
    if (txt.empty()) return;
    int tw = 0, th = 0;
    SDL_Texture* tex = makeText(r, f, txt, c, &tw, &th);
    if (!tex) return;
    if (maxW > 0 && tw > maxW) tw = maxW;
    if (right) x -= tw;
    SDLRect dst{x, y, tw, th};
    MY_RENDER_COPY(r, tex, nullptr, &dst);
    SDL_DestroyTexture(tex);
}

// Draw multiline text, splitting on '\n'
static int drawMultiline(SDL_Renderer* r, TTF_Font* f,
                          const std::string& txt, SDL_Color c,
                          int x, int y, int maxW)
{
    int lineH = TTF_FontLineSkip(f);
    std::string line;
    int cy = y;
    for (char ch : txt) {
        if (ch == '\n') {
            drawText(r, f, line, c, x, cy, maxW);
            line.clear();
            cy += lineH;
        } else {
            line += ch;
        }
    }
    if (!line.empty()) {
        drawText(r, f, line, c, x, cy, maxW);
        cy += lineH;
    }
    return cy - y;
}

// ─── Try to find a usable system font ────────────────────────────────────────
static const char* kFontCandidates[] = {
    // Linux
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/TTF/DejaVuSans.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    "/usr/share/fonts/truetype/ubuntu/Ubuntu-R.ttf",
    "/usr/share/fonts/truetype/freefont/FreeSans.ttf",
    "/usr/share/fonts/opentype/freefont/FreeSans.otf",
    // macOS
    "/System/Library/Fonts/Helvetica.ttc",
    "/Library/Fonts/Arial.ttf",
    "/System/Library/Fonts/SFNSText.ttf",
    // Windows
    "C:/Windows/Fonts/arial.ttf",
    "C:/Windows/Fonts/segoeui.ttf",
    "C:/Windows/Fonts/tahoma.ttf",
    // Fallback same dir
    "font.ttf",
    nullptr
};

static const char* findFont() {
    for (int i = 0; kFontCandidates[i]; ++i) {
        SDL_RWops* f = SDL_RWFromFile(kFontCandidates[i], "rb");
        if (f) { SDL_RWclose(f); return kFontCandidates[i]; }
    }
    return nullptr;
}

// ─── Layout constants ─────────────────────────────────────────────────────────
static const int WIN_W       = 920;
static const int WIN_H       = 640;
static const int PAD         = 12;
static const int TAB_H       = 42;
static const int HEADER_H    = 36;
static const int ROW_H       = 34;
static const int DETAIL_H    = 200;
static const int TITLE_H     = 48;

// Column x-offsets (relative to list area left)
static const int COL_NAME    =   0;
static const int COL_MAP     = 250;
static const int COL_MODE    = 400;
static const int COL_PLAYERS = 555;
static const int COL_PING    = 645;
static const int COL_STATUS  = 720;
static const int LIST_RIGHT  = 880;

// ─── Application state ───────────────────────────────────────────────────────
struct AppState {
    int  activeTab    = 0;   // 0 Online, 1 Queue, 2 Offline
    int  hoveredRow   = -1;
    int  selectedRow  = -1;
    int  mouseX = 0, mouseY = 0;
    bool running      = true;
};

// ─── Filter servers by tab ────────────────────────────────────────────────────
static std::vector<int> tabServers(int tab) {
    Status want = tab == 0 ? Status::Online :
                  tab == 1 ? Status::Queue  : Status::Offline;
    std::vector<int> out;
    for (int i = 0; i < (int)g_servers.size(); ++i)
        if (g_servers[i].status == want) out.push_back(i);
    return out;
}

static int countByStatus(Status s) {
    return (int)std::count_if(g_servers.begin(), g_servers.end(),
        [s](const Server& sv){ return sv.status == s; });
}

// ─── Ping colour helper ────────────────────────────────────────────────────────
static SDL_Color pingColor(int ping) {
    if (ping < 0)   return C_DIM;
    if (ping <= 30) return C_GREEN;
    if (ping <= 80) return C_YELLOW;
    return C_RED;
}

// ─── Draw ─────────────────────────────────────────────────────────────────────
static void render(SDL_Renderer* rnd, const FontSet& fonts, AppState& st) {
    // Background
    fillRect(rnd, 0, 0, WIN_W, WIN_H, C_BG);

    // ── Title bar ─────────────────────────────────────────────────────────
    fillRect(rnd, 0, 0, WIN_W, TITLE_H, C_PANEL);
    drawBorder(rnd, 0, TITLE_H-1, WIN_W, 1, C_BORDER);
    drawText(rnd, fonts.large, "SERVER  BROWSER", C_ACCENT, PAD*2, 14);

    // Total online stat (top right)
    int totalOnline = countByStatus(Status::Online);
    char buf[64];
    snprintf(buf, sizeof(buf), "%d servers online", totalOnline);
    drawText(rnd, fonts.med, buf, C_DIM, WIN_W - 200, 16);

    // ── Tab bar ───────────────────────────────────────────────────────────
    int tabY = TITLE_H;
    const char* tabLabels[] = {"Online", "In Queue", "Offline"};
    Status      tabStatus[] = {Status::Online, Status::Queue, Status::Offline};
    int tabW = WIN_W / 3;

    for (int t = 0; t < 3; ++t) {
        int tx = t * tabW;
        SDL_Color bg = (t == st.activeTab) ? C_TAB_ACTIVE :
                        (st.mouseX >= tx && st.mouseX < tx + tabW &&
                         st.mouseY >= tabY && st.mouseY < tabY + TAB_H)
                            ? C_TAB_HOVER : C_TAB_IDLE;
        fillRect(rnd, tx, tabY, tabW, TAB_H, bg);
        if (t == st.activeTab)
            fillRect(rnd, tx, tabY + TAB_H - 3, tabW, 3, C_ACCENT);

        int cnt = countByStatus(tabStatus[t]);
        snprintf(buf, sizeof(buf), "%s  (%d)", tabLabels[t], cnt);

        SDL_Color labelCol = (t == st.activeTab) ? C_TEXT : C_DIM;
        int lw = 0, lh = 0;
        SDL_Texture* lt = makeText(rnd, fonts.med, buf, labelCol, &lw, &lh);
        if (lt) {
            SDLRect dst{tx + (tabW - lw) / 2, tabY + (TAB_H - lh) / 2,
                        lw, lh};
            MY_RENDER_COPY(rnd, lt, nullptr, &dst);
            SDL_DestroyTexture(lt);
        }
        // Vertical separator
        if (t < 2) fillRect(rnd, tx + tabW - 1, tabY, 1, TAB_H, C_BORDER);
    }
    // Tab bottom border
    fillRect(rnd, 0, tabY + TAB_H, WIN_W, 1, C_BORDER);

    // ── Column headers ────────────────────────────────────────────────────
    int hdrY = TITLE_H + TAB_H + 1;
    fillRect(rnd, 0, hdrY, WIN_W, HEADER_H, C_PANEL);

    auto hdr = [&](const char* s, int x, bool rightAlign = false) {
        drawText(rnd, fonts.small, s, C_HEADER, PAD + x, hdrY + 10, 0, rightAlign);
    };
    hdr("SERVER NAME",   COL_NAME);
    hdr("MAP",           COL_MAP);
    hdr("MODE",          COL_MODE);
    hdr("PLAYERS",       COL_PLAYERS);
    hdr("PING",          COL_PING + 30, true);
    hdr("STATUS",        COL_STATUS);
    fillRect(rnd, 0, hdrY + HEADER_H, WIN_W, 1, C_BORDER);

    // ── Server rows ───────────────────────────────────────────────────────
    auto indices = tabServers(st.activeTab);
    int listTopY = hdrY + HEADER_H + 1;
    int listMaxH = WIN_H - listTopY - DETAIL_H - 1;

    // ── Selected server detail panel (bottom) ─────────────────────────────
    int detailY = WIN_H - DETAIL_H;
    fillRect(rnd, 0, detailY - 1, WIN_W, 1, C_BORDER);
    fillRect(rnd, 0, detailY, WIN_W, DETAIL_H, C_DETAIL_BG);

    const Server* sel = nullptr;
    if (st.selectedRow >= 0 && st.selectedRow < (int)indices.size())
        sel = &g_servers[indices[st.selectedRow]];

    if (sel) {
        // Left column — description
        int dpx = PAD * 2;
        int dpy = detailY + PAD;
        drawText(rnd, fonts.large, sel->name, C_TEXT, dpx, dpy);
        dpy += 26;
        std::string mapMode = sel->map + "  ·  " + sel->gameMode;
        drawText(rnd, fonts.small, mapMode, C_DIM, dpx, dpy);
        dpy += 20;
        fillRect(rnd, dpx, dpy, 420, 1, C_BORDER);
        dpy += 8;
        drawMultiline(rnd, fonts.small, sel->description, C_TEXT, dpx, dpy, 420);

        // Right column — stats box
        int sbx = WIN_W - 260;
        int sby = detailY + PAD;
        fillRect(rnd, sbx - PAD, sby, 240, DETAIL_H - PAD * 2, C_PANEL);
        drawBorder(rnd, sbx - PAD, sby, 240, DETAIL_H - PAD * 2, C_BORDER);

        int sy = sby + 12;
        auto stat = [&](const char* label, const std::string& val, SDL_Color vc) {
            drawText(rnd, fonts.small, label, C_DIM,  sbx, sy);
            drawText(rnd, fonts.med,   val,   vc,     sbx, sy + 14);
            sy += 42;
        };

        snprintf(buf, sizeof(buf), "%d / %d", sel->players, sel->maxPlayers);
        stat("CURRENT PLAYERS", buf,
             (sel->players == sel->maxPlayers) ? C_RED : C_GREEN);

        snprintf(buf, sizeof(buf), "%d  (all-time record)", sel->peakPlayers);
        stat("MAX PLAYERS ONLINE", buf, C_YELLOW);

        if (sel->ping >= 0) {
            snprintf(buf, sizeof(buf), "%d ms", sel->ping);
            stat("PING", buf, pingColor(sel->ping));
        } else {
            stat("PING", "—  server offline", C_DIM);
        }

        const char* statusStr =
            sel->status == Status::Online  ? "● ONLINE"  :
            sel->status == Status::Queue   ? "◌ IN QUEUE" : "✕ OFFLINE";
        SDL_Color sc = sel->status == Status::Online  ? C_GREEN :
                       sel->status == Status::Queue   ? C_YELLOW : C_RED;
        drawText(rnd, fonts.med, statusStr, sc, sbx, sy);
    } else {
        drawText(rnd, fonts.med, "Select a server to view details.", C_DIM,
                 PAD * 2, detailY + DETAIL_H / 2 - 8);
    }

    // ── Draw rows ─────────────────────────────────────────────────────────
    int clippedRows = listMaxH / ROW_H;
    for (int i = 0; i < (int)indices.size() && i < clippedRows; ++i) {
        const Server& sv = g_servers[indices[i]];
        int ry = listTopY + i * ROW_H;

        bool hov = (st.mouseX >= 0 && st.mouseX < WIN_W &&
                    st.mouseY >= ry && st.mouseY < ry + ROW_H);
        bool isSel = (i == st.selectedRow);

        SDL_Color rowBg = isSel ? C_SEL :
                          hov   ? C_TAB_HOVER :
                          (i % 2 == 0) ? C_ROW : C_ROW_ALT;
        fillRect(rnd, 0, ry, WIN_W, ROW_H, rowBg);

        if (isSel) drawBorder(rnd, 0, ry, WIN_W, ROW_H, C_ACCENT);

        int ty = ry + (ROW_H - 15) / 2;

        // Name
        drawText(rnd, fonts.med, sv.name, C_TEXT, PAD + COL_NAME, ty, 190);
        // Map
        drawText(rnd, fonts.small, sv.map, C_DIM, PAD + COL_MAP, ty + 1, 140);
        // Mode
        drawText(rnd, fonts.small, sv.gameMode, C_DIM, PAD + COL_MODE, ty + 1, 145);
        // Players — bar + text
        {
            float fill = sv.maxPlayers > 0 ? (float)sv.players / sv.maxPlayers : 0.f;
            SDL_Color barFg = fill >= 1.f ? C_RED : fill >= 0.7f ? C_YELLOW : C_GREEN;
            int barX = PAD + COL_PLAYERS;
            int barY = ry + ROW_H - 6;
            fillRect(rnd, barX, barY, 80, 3, C_BORDER);
            fillRect(rnd, barX, barY, (int)(80 * fill), 3, barFg);
            snprintf(buf, sizeof(buf), "%d/%d", sv.players, sv.maxPlayers);
            drawText(rnd, fonts.small, buf, barFg, barX, ty + 1, 80);
        }
        // Ping
        if (sv.ping >= 0) {
            snprintf(buf, sizeof(buf), "%d ms", sv.ping);
            drawText(rnd, fonts.small, buf, pingColor(sv.ping),
                     PAD + COL_PING + 30, ty + 1, 0, true);
        } else {
            drawText(rnd, fonts.small, "—", C_DIM, PAD + COL_PING, ty + 1);
        }
        // Status badge
        {
            const char* label;
            SDL_Color   bc;
            if      (sv.status == Status::Online)  { label = "ONLINE";   bc = C_GREEN;  }
            else if (sv.status == Status::Queue)    { label = "IN QUEUE"; bc = C_YELLOW; }
            else                                    { label = "OFFLINE";  bc = C_RED;    }
            int lw = 0, lh = 0;
            SDL_Texture* bt = makeText(rnd, fonts.small, label, bc, &lw, &lh);
            if (bt) {
                int bx = PAD + COL_STATUS;
                int by = ry + (ROW_H - 18) / 2;
                fillRect(rnd, bx - 4, by - 2, lw + 8, lh + 4, C_PANEL);
                drawBorder(rnd, bx - 4, by - 2, lw + 8, lh + 4, bc);
                SDLRect dst{bx, by, lw, lh};
                MY_RENDER_COPY(rnd, bt, nullptr, &dst);
                SDL_DestroyTexture(bt);
            }
        }
        // Row separator
        fillRect(rnd, 0, ry + ROW_H - 1, WIN_W, 1, C_BORDER);
    }

    // Empty state
    if (indices.empty()) {
        const char* msgs[] = { "No online servers found.", "No servers in queue.", "No offline servers." };
        drawText(rnd, fonts.med, msgs[st.activeTab], C_DIM,
                 WIN_W / 2 - 100, listTopY + 40);
    }

    SDL_RenderPresent(rnd);
}

// ─── Main ─────────────────────────────────────────────────────────────────────
int main(int /*argc*/, char* /*argv*/[]) {
    if (!MY_INIT(SDL_INIT_VIDEO)) {
        SDL_Log("SDL_Init failed: %s", SDL_GetError());
        return 1;
    }
    if (TTF_Init() != 0) {
        SDL_Log("TTF_Init failed: %s", TTF_GetError());
        MY_QUIT();
        return 1;
    }

    const char* fontPath = findFont();
    if (!fontPath) {
        SDL_Log("No system font found. Place font.ttf next to the executable.");
        TTF_Quit();
        MY_QUIT();
        return 1;
    }
    SDL_Log("Using font: %s", fontPath);

    FontSet fonts;
    fonts.large = TTF_OpenFont(fontPath, 18);
    fonts.med   = TTF_OpenFont(fontPath, 14);
    fonts.small = TTF_OpenFont(fontPath, 12);

    if (!fonts.large || !fonts.med || !fonts.small) {
        SDL_Log("TTF_OpenFont failed: %s", TTF_GetError());
        TTF_Quit();
        MY_QUIT();
        return 1;
    }
    // Bold weight for large font if supported
    // TTF_SetFontStyle(fonts.large, TTF_STYLE_BOLD);

    SDL_Window*   window = nullptr;
    SDL_Renderer* rnd    = nullptr;

#ifdef USE_SDL3
    window = SDL_CreateWindow("Server Browser", WIN_W, WIN_H, 0);
    if (!window) { SDL_Log("CreateWindow: %s", SDL_GetError()); return 1; }
    rnd = SDL_CreateRenderer(window, nullptr);
    if (!rnd)    { SDL_Log("CreateRenderer: %s", SDL_GetError()); return 1; }
    SDL_SetRenderVSync(rnd, 1);
#else
    SDL_CreateWindowAndRenderer(WIN_W, WIN_H, SDL_WINDOW_SHOWN, &window, &rnd);
    if (!window || !rnd) {
        SDL_Log("Window/Renderer: %s", SDL_GetError());
        return 1;
    }
    SDL_SetWindowTitle(window, "Server Browser");
    SDL_RenderSetVSync(rnd, 1);
#endif

    SDL_SetRenderDrawBlendMode(rnd, SDL_BLENDMODE_BLEND);

    AppState st;

    while (st.running) {
        SDL_Event ev;
        while (SDL_PollEvent(&ev)) {
            if (ev.type == SDL_QUIT) {
                st.running = false;
            }
            else if (ev.type == SDL_KEYDOWN &&
                     ev.key.keysym.sym == SDLK_ESCAPE) {
                st.running = false;
            }
            else if (ev.type == SDL_MOUSEMOTION) {
                st.mouseX = ev.motion.x;
                st.mouseY = ev.motion.y;

                // Update hovered row
                int listTopY = TITLE_H + TAB_H + 1 + HEADER_H + 1;
                if (st.mouseY >= listTopY && st.mouseY < WIN_H - DETAIL_H) {
                    st.hoveredRow = (st.mouseY - listTopY) / ROW_H;
                } else {
                    st.hoveredRow = -1;
                }
            }
            else if (ev.type == SDL_MOUSEBUTTONDOWN &&
                     ev.button.button == SDL_BUTTON_LEFT) {
                int cx = ev.button.x, cy = ev.button.y;

                // Tab click
                if (cy >= TITLE_H && cy < TITLE_H + TAB_H) {
                    int newTab = cx / (WIN_W / 3);
                    if (newTab != st.activeTab) {
                        st.activeTab   = newTab;
                        st.selectedRow = -1;
                    }
                }
                // Row click
                int listTopY = TITLE_H + TAB_H + 1 + HEADER_H + 1;
                if (cy >= listTopY && cy < WIN_H - DETAIL_H) {
                    int row = (cy - listTopY) / ROW_H;
                    auto ids = tabServers(st.activeTab);
                    if (row < (int)ids.size()) {
                        st.selectedRow = (st.selectedRow == row) ? -1 : row;
                    }
                }
            }
        }

        render(rnd, fonts, st);
        SDL_Delay(16);
    }

    // Cleanup
    TTF_CloseFont(fonts.large);
    TTF_CloseFont(fonts.med);
    TTF_CloseFont(fonts.small);
    SDL_DestroyRenderer(rnd);
    SDL_DestroyWindow(window);
    TTF_Quit();
    MY_QUIT();
    return 0;
}