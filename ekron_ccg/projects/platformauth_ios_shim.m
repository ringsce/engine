// Objective-C shim for Game Center authentication, called from Pascal via
// platformauth_ios.inc. GKLocalPlayer.authenticateHandler takes a block,
// and FPC's Objective-C block support isn't something to lean on here, so
// the block lives in plain Objective-C and hands its result back across a
// C callback instead.
//
// Compiled separately with clang (see build_ios_macos.sh) and linked
// alongside the FPC-compiled object files.

#import <GameKit/GameKit.h>
#import <UIKit/UIKit.h>

typedef void (*EkronGameCenterCallback)(const char *playerId, const char *displayName, const char *errorMessage);

static EkronGameCenterCallback gCallback = NULL;

void Ekron_GameCenter_Authenticate(EkronGameCenterCallback callback) {
    gCallback = callback;
    GKLocalPlayer *player = [GKLocalPlayer localPlayer];
    player.authenticateHandler = ^(UIViewController *viewController, NSError *error) {
        if (viewController != nil) {
            // GameKit wants to present its sign-in UI, which needs the
            // app's root UIViewController - not wired up yet since SDL
            // owns the window/root VC on iOS. Report unavailable for now
            // instead of silently dropping the sign-in flow.
            if (gCallback) gCallback(NULL, NULL, "Game Center sign-in UI required (not yet wired to SDL's root view controller)");
            return;
        }
        if (error != nil) {
            if (gCallback) gCallback(NULL, NULL, [[error localizedDescription] UTF8String]);
            return;
        }

        GKLocalPlayer *p = [GKLocalPlayer localPlayer];
        if (p.isAuthenticated) {
            NSString *pid = p.teamPlayerID;
            NSString *name = p.displayName;
            if (gCallback) gCallback([pid UTF8String], [name UTF8String], NULL);
        } else {
            if (gCallback) gCallback(NULL, NULL, "Not authenticated");
        }
    };
}
