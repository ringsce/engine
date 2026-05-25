# Ekron CCG – SDL2 login / register + MySQL

Auth phase is now wired into your existing `ccg_sdl.lpr`. The program starts
on the login screen, and only after a successful login or registration does
it create the `TEkronMobileUI` and start the game.

## What changed vs. your original `ccg_sdl.lpr`

| Concern             | Before                               | After                                                              |
| ------------------- | ------------------------------------ | ------------------------------------------------------------------ |
| Phases              | Single phase: game from launch       | Two phases: `apAuth` → `apGame` after sign-in                       |
| Units               | `EkronGame, EkronMobileUI, EkronCombat, EkronDice` | + `unit_ui, unit_db, unit_screens, IniFiles`                        |
| MySQL               | none                                 | `TGameDB` opened at startup from `config.ini`                       |
| Fonts               | one path used directly by `TEkronMobileUI` | also loaded into three `PTTF_Font` sizes for the auth screens       |
| Text input          | not enabled                          | `SDL_StartTextInput` while in auth phase, stopped during game       |
| Mouse routing       | always to `mobileUI.HandleTouch*`    | routed to `authApp` in auth phase, `mobileUI` in game phase         |
| Keys                | `ESC` quit, `N` new game             | `ESC` quit, `N` new game, `L` log out (returns to auth)             |
| Logout              | n/a                                  | `L` key tears down the `TEkronMobileUI`, resets auth UI             |
| Login handoff       | n/a                                  | `TApp.OnLoginSuccess` → `TAppController.HandleLoginSuccess`         |

## File layout

```
ccg_auth/
├── ccg_sdl.lpr        your program, now with auth phase in front
├── unit_screens.pas   login / register screens, parameterized window size
├── unit_ui.pas        buttons, text boxes, drawing helpers
├── unit_db.pas        MySQL via sqldb + mysql57conn, SHA-256+salt hashing
├── schema.sql         users / profiles / cards / decks tables
├── config.ini         DB credentials and window settings
└── assets/            (your existing assets folder, fonts, etc.)
```

`EkronGame`, `EkronMobileUI`, `EkronCombat`, `EkronDice` are your existing
units – this project just consumes them, it doesn't ship them.

## Setup

1. Install **MySQL 5.7 or 8.x**, then:
   ```bash
   mysql -u root -p < schema.sql
   mysql -u root -p -e "
     CREATE USER 'ccg_app'@'localhost' IDENTIFIED BY 'change_me_strong';
     GRANT SELECT, INSERT, UPDATE, DELETE ON ccg_game.* TO 'ccg_app'@'localhost';
     FLUSH PRIVILEGES;
   "
   ```
   For MySQL 8, swap `mysql57conn` → `mysql80conn` and
   `TMySQL57Connection` → `TMySQL80Connection` in `unit_db.pas`.

2. Edit `config.ini` with your DB credentials.

3. Make sure the SDL2 Pascal bindings (units `SDL2`, `SDL2_ttf`) are on your
   unit search path, along with `sqldb`, `mysql57conn`, `fpsha256`,
   `IniFiles`.

4. Build with FPC or Lazarus. With FPC directly:
   ```bash
   fpc -MObjFPC -Sh -O2 ccg_sdl.lpr
   ```
   On macOS the existing `{$LINKEROPTIONS}` block stays in place. The
   default font is `/System/Library/Fonts/Helvetica.ttc` as in your
   original – `TTF_OpenFont` handles `.ttc` (it picks face 0).

## Runtime keys

| Key   | Effect                                                |
| ----- | ----------------------------------------------------- |
| `Esc` | quit the program (any phase)                          |
| Tab   | (auth) move focus to next field                       |
| Enter | (auth) submit current form                            |
| `N`   | (game) start a new game                               |
| `L`   | (game) log out and return to the login screen         |

After login the `TAppController.HandleLoginSuccess` method receives the
authenticated `TUserInfo` (id, email, username) and stores it in the global
`currentUser`. Use that in `EkronGame` / `EkronMobileUI` to load decks,
gold, collection, etc., from `user_cards` / `decks` / `player_profiles`.

## How to use the user info from inside Ekron units

The global `currentUser: TUserInfo` is set just before `EnterGamePhase`
creates the UI, so you can read it from anywhere in the program. The clean
way is to pass it to your game when you create it. Example:

```pascal
// in EnterGamePhase, instead of the bare Create+InitializeGame:
mobileUI := TEkronMobileUI.Create(renderer, WINDOW_WIDTH, WINDOW_HEIGHT, FONT_PATH);
mobileUI.SetCurrentUser(currentUser.Id, currentUser.Username);  // <-- add this method
mobileUI.InitializeGame;
```

Then in `EkronMobileUI` (or `EkronGame`), use that user id to query
`player_profiles`, `user_cards`, and `decks` through the same `TGameDB`
instance. If you want the game units to share `db`, expose it through a
unit-level getter, e.g. add to `unit_db.pas`:

```pascal
var GameDb: TGameDB = nil;   // set in ccg_sdl.lpr after InitializeDatabase
```

…then the game units can `uses unit_db` and use `GameDb.SomeQuery(...)`
without re-opening a connection.

## Security notes (still apply)

- SHA-256 + per-user salt is fine for a hobby build; swap for **bcrypt** or
  **argon2** before going to production. Only `HashPassword` in
  `unit_db.pas` needs to change.
- All SQL goes through parameterized queries (`ParamByName`).
- The MySQL user in `config.ini` should not be `root`; use the limited
  `ccg_app` account.
- Don't commit `config.ini` – it has the DB password in plaintext.
