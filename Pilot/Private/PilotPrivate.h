#import <UIKit/UIKit.h>
#import <XCTest/XCTest.h>

NS_ASSUME_NONNULL_BEGIN

/// The parts of XCTest that have no public name: synthesized touches, encoded
/// screenshots and accessibility snapshots of whatever app is in front. Every
/// class is looked up at run time, so a version of Xcode that renames one makes
/// a call fail with an error, never a crash at launch.
@interface MDPilotPrivate : NSObject

/// Runs the block and turns an Objective-C exception into an error.
+ (BOOL)performBlock:(NS_NOESCAPE void (^)(void))block error:(NSError *_Nullable *_Nullable)error NS_SWIFT_NAME(attempt(_:));

/// XCTest waits for an app to stop animating before and after it acts. The Pilot looks at the screen itself.
+ (void)disableQuiescenceWaits;

/// One finger for each path. A path is touched down at its first point, moved through the rest and lifted at the last;
/// offsets are seconds from the start of the gesture, one for each point.
///
/// This comes back as the gesture ends, without the wait to be told that it was delivered: the test daemon
/// says so about a quarter of a second later, and the screen is already answering by then.
/// waitUntilDelivered waits for what is still owed and says how it went. It is called before anything else
/// is sent, since the daemon performs one gesture at a time, and before a request is answered.
+ (BOOL)synthesizeTouchPaths:(NSArray<NSArray<NSValue *> *> *)paths
                     offsets:(NSArray<NSArray<NSNumber *> *> *)offsets
                 orientation:(UIInterfaceOrientation)orientation
                       error:(NSError *_Nullable *_Nullable)error NS_SWIFT_NAME(touch(paths:offsets:orientation:));

+ (BOOL)waitUntilDelivered:(NSError *_Nullable *_Nullable)error NS_SWIFT_NAME(waitUntilDelivered());

/// Types into whatever has the keyboard, at this many characters a second. It comes back when the daemon
/// says that all of it was delivered.
+ (BOOL)typeText:(NSString *)text typingSpeed:(NSUInteger)speed error:(NSError *_Nullable *_Nullable)error NS_SWIFT_NAME(type(_:speed:));

/// The whole screen at its own resolution, encoded by the test daemon.
+ (nullable NSData *)screenshotDataWithUTI:(NSString *)uti quality:(double)quality error:(NSError *_Nullable *_Nullable)error NS_SWIFT_NAME(screenshot(uti:quality:));

/// Opens an app, or brings it to the front, through the test daemon. Unlike XCUIApplication.activate() this
/// answers at once when the app is not installed.
+ (BOOL)launchApplication:(NSString *)bundleID timeout:(NSTimeInterval)timeout error:(NSError *_Nullable *_Nullable)error NS_SWIFT_NAME(launch(_:timeout:));
+ (BOOL)openURL:(NSURL *)url timeout:(NSTimeInterval)timeout error:(NSError *_Nullable *_Nullable)error NS_SWIFT_NAME(open(_:timeout:));

/// Asks Siri in words, through the test daemon, and waits no longer than the timeout to hear that Siri has
/// taken them. XCUISiriService goes on to wait a minute for Siri's window to say it is ready, which on
/// iOS 27 it never does, and nothing else can be done in that minute.
+ (BOOL)askSiri:(NSString *)text timeout:(NSTimeInterval)timeout error:(NSError *_Nullable *_Nullable)error NS_SWIFT_NAME(askSiri(_:timeout:));

/// The apps showing on screen, front first.
+ (NSArray<NSNumber *> *)activeApplicationPIDs NS_SWIFT_NAME(activeApplicationPIDs());
+ (nullable NSString *)bundleIdentifierForPID:(pid_t)pid NS_SWIFT_NAME(bundleIdentifier(pid:));
+ (nullable id<XCUIElementSnapshot>)snapshotForPID:(pid_t)pid error:(NSError *_Nullable *_Nullable)error NS_SWIFT_NAME(snapshot(pid:));

/// Says that the Pilot has begun to serve. A process that has not said so ten seconds after it was opened
/// on an iPhone gives the screen back to mind and leaves, so that it can be opened afresh.
+ (void)started NS_SWIFT_NAME(started());

/// The attributes and parameters a snapshot is asked for, for the status page.
+ (NSString *)snapshotRequest NS_SWIFT_NAME(snapshotRequest());

/// What was found at run time, for the status page.
+ (NSString *)diagnostics NS_SWIFT_NAME(diagnostics());

@end

NS_ASSUME_NONNULL_END
