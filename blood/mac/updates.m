// New versions of Manette. Sparkle (sparkle-project.org) looks for them, once a day if the user
// agrees when it asks, and puts them in place. Only the app people download carries it (see
// scripts/build-blood-app.sh): it is loaded as Manette opens, and not linked.

#import <AppKit/AppKit.h>
#include <stdint.h>

// What Manette asks of Sparkle.
@protocol ManetteUpdater
@property(nonatomic) BOOL automaticallyChecksForUpdates;
@end

@protocol ManetteUpdaterController
- (instancetype)initWithStartingUpdater:(BOOL)start updaterDelegate:(id)updater userDriverDelegate:(id)driver;
- (id<ManetteUpdater>)updater;
- (void)checkForUpdates:(id)sender;
@end

// The menu's switch: whether Manette looks for a new version by itself.
@interface ManetteUpdateSwitch : NSObject <NSMenuItemValidation>
@property(nonatomic) id<ManetteUpdaterController> controller;
@end

@implementation ManetteUpdateSwitch
- (void)flip:(NSMenuItem *)item {
    (void)item;
    id<ManetteUpdater> updater = self.controller.updater;
    updater.automaticallyChecksForUpdates = !updater.automaticallyChecksForUpdates;
}
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    item.state = self.controller.updater.automaticallyChecksForUpdates ? NSControlStateValueOn : NSControlStateValueOff;
    return YES;
}
@end

// The two lines about updates, once Sparkle has started; none in an app that does not carry it.
static NSArray<NSMenuItem *> *manette_update_lines(void) {
    NSURL *place = [NSBundle.mainBundle.privateFrameworksURL URLByAppendingPathComponent:@"Sparkle.framework"];
    NSBundle *sparkle = place == nil ? nil : [NSBundle bundleWithURL:place];
    if (![sparkle load]) {
        return @[];
    }
    // Kept for as long as Manette runs: a menu item does not keep its target.
    static ManetteUpdateSwitch *kept = nil;
    kept = [[ManetteUpdateSwitch alloc] init];
    Class controller = [sparkle classNamed:@"SPUStandardUpdaterController"];
    kept.controller = [(id<ManetteUpdaterController>)[controller alloc] initWithStartingUpdater:YES updaterDelegate:nil userDriverDelegate:nil];

    NSMenuItem *check = [[NSMenuItem alloc] initWithTitle:@"Check for Updates…" action:@selector(checkForUpdates:) keyEquivalent:@""];
    check.target = kept.controller;
    NSMenuItem *by_itself = [[NSMenuItem alloc] initWithTitle:@"Check for Updates Automatically" action:@selector(flip:) keyEquivalent:@""];
    by_itself.target = kept;
    return @[check, by_itself];
}

// Puts first, in the menu that has Manette's name, which version this is and how to have the next
// one, which Manette starts looking for. 1 once done, 0 while the menu is not there. Called until
// it is, and no more.
int32_t manette_version_menu(void) {
    @autoreleasepool {
        NSMenu *menu = NSApp.mainMenu.itemArray.firstObject.submenu;
        if (menu == nil) {
            return 0;
        }
        NSMenuItem *about = [[NSMenuItem alloc] initWithTitle:@"About Manette" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
        about.target = NSApp;
        NSArray<NSMenuItem *> *lines = [@[about] arrayByAddingObjectsFromArray:manette_update_lines()];
        [menu insertItem:NSMenuItem.separatorItem atIndex:0];
        for (NSMenuItem *line in lines.reverseObjectEnumerator) {
            [menu insertItem:line atIndex:0];
        }
        return 1;
    }
}
