#import "PilotPrivate.h"
#import <objc/message.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import <TargetConditionals.h>

/// Whether the Pilot has begun to serve. See the watch over the start, at the end of this file.
static atomic_bool MDDidStart;

// Private XCTest methods, declared so the compiler knows their signatures.
// Nothing here is linked: classes come from NSClassFromString.

@protocol MDPointerEventPath <NSObject>
- (instancetype)initForTouchAtPoint:(CGPoint)point offset:(double)offset;
- (instancetype)initForTextInput;
- (void)moveToPoint:(CGPoint)point atOffset:(double)offset;
- (void)liftUpAtOffset:(double)offset;
- (void)typeText:(NSString *)text atOffset:(double)offset typingSpeed:(unsigned long long)speed shouldRedact:(BOOL)redact;
@end

@protocol MDSynthesizedEventRecord <NSObject>
- (instancetype)initWithName:(NSString *)name interfaceOrientation:(long long)orientation;
- (void)addPointerEventPath:(id)path;
- (BOOL)synthesizeWithError:(NSError **)error;
@end

@protocol MDEventSynthesizer <NSObject>
- (void)synthesizeEvent:(id)event completion:(void (^)(NSError *))completion;
@end

@protocol MDImageEncoding <NSObject>
- (instancetype)initWithUniformTypeIdentifier:(NSString *)identifier compressionQuality:(double)quality;
@end

@protocol MDScreen <NSObject>
- (id)screenshotWithPreferredEncoding:(id)encoding rect:(CGRect)rect error:(NSError **)error;
@end

@protocol MDImage <NSObject>
- (NSData *)data;
- (id)internalImage;
@end

@protocol MDAccessibilityElement <NSObject>
+ (instancetype)elementWithProcessIdentifier:(int)pid;
- (int)processIdentifier;
@end

@protocol MDAccessibilityInterface <NSObject>
- (NSArray *)activeApplications;
- (NSDictionary *)defaultParameters;
- (id)requestSnapshotForElement:(id)element attributes:(NSArray *)attributes parameters:(NSDictionary *)parameters error:(NSError **)error;
@end

@protocol MDElementSnapshotClass <NSObject>
+ (NSArray *)sanitizedElementSnapshotHierarchyAttributesForAttributes:(nullable NSArray *)attributes isMacOS:(BOOL)macOS;
@end

@protocol MDSnapshotResult <NSObject>
- (id)rootElementSnapshot;
@end

@protocol MDDevice <NSObject>
- (id)eventSynthesizer;
- (id)accessibilityInterface;
@end

@protocol MDDaemonProxy <NSObject>
- (void)_XCT_requestBundleIDForPID:(int)pid reply:(void (^)(NSString *, NSError *))reply;
- (void)_XCT_launchApplicationWithBundleID:(NSString *)bundleID arguments:(NSArray *)arguments environment:(NSDictionary *)environment completion:(void (^)(NSError *))completion;
- (void)_XCT_openDefaultApplicationForURL:(NSURL *)url completion:(void (^)(BOOL, NSError *))completion;
@end

// The daemon's answer to being asked to start Siri has had two shapes. Which one this Xcode has is read
// from the protocol at run time, and the block that matches it is the one handed over.
@protocol MDSiriAsking <NSObject>
- (void)_XCT_startSiriUIRequestWithText:(NSString *)text completion:(void (^)(NSError *))completion;
@end

@protocol MDSiriAskingFlagged <NSObject>
- (void)_XCT_startSiriUIRequestWithText:(NSString *)text completion:(void (^)(BOOL, NSError *))completion;
@end

extern const char *_Nullable _protocol_getMethodTypeEncoding(Protocol *protocol, SEL selector, BOOL isRequiredMethod, BOOL isInstanceMethod);

@protocol MDDaemonSession <NSObject>
+ (instancetype)sharedSession;
- (id)daemonProxy;
@end

/// A gesture that has been sent and not yet answered for.
@interface MDPendingGesture : NSObject
@property(nonatomic, strong) dispatch_semaphore_t done;
@property(atomic, strong, nullable) NSError *failure;
@end

@implementation MDPendingGesture
@end

static MDPendingGesture *MDPending;

static NSString *const MDErrorDomain = @"org.kaizosha.mind.Pilot";
static NSString *MDScreenshotClassName = @"-";

static NSError *MDError(NSString *message) {
  return [NSError errorWithDomain:MDErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: message}];
}

static void MDSetError(NSError **error, NSString *message) {
  if (error != NULL) {
    *error = MDError(message);
  }
}

@implementation MDPilotPrivate

+ (BOOL)performBlock:(NS_NOESCAPE void (^)(void))block error:(NSError **)error {
  @try {
    block();
    return YES;
  } @catch (NSException *exception) {
    MDSetError(error, [NSString stringWithFormat:@"%@: %@", exception.name, exception.reason ?: @""]);
    return NO;
  }
}

+ (void)disableQuiescenceWaits {
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    Class process = NSClassFromString(@"XCUIApplicationProcess");
    Method plain = class_getInstanceMethod(process, NSSelectorFromString(@"waitForQuiescenceIncludingAnimationsIdle:isPreEvent:"));
    if (plain != NULL) {
      method_setImplementation(plain, imp_implementationWithBlock(^(id receiver, BOOL animations, BOOL preEvent) {}));
    }
    Method withActivity = class_getInstanceMethod(process, NSSelectorFromString(@"waitForQuiescenceIncludingAnimationsIdle:usingActivity:isPreEvent:"));
    if (withActivity != NULL) {
      method_setImplementation(withActivity, imp_implementationWithBlock(^(id receiver, BOOL animations, id activity, BOOL preEvent) {}));
    }
  });
}

+ (BOOL)synthesize:(id<MDSynthesizedEventRecord>)record error:(NSError **)error {
  @try {
    if ([record respondsToSelector:@selector(synthesizeWithError:)]) {
      return [record synthesizeWithError:error];
    }
    id<MDEventSynthesizer> synthesizer = [(id<MDDevice>)XCUIDevice.sharedDevice eventSynthesizer];
    if (![synthesizer respondsToSelector:@selector(synthesizeEvent:completion:)]) {
      MDSetError(error, @"This Xcode has no event synthesizer the Pilot knows.");
      return NO;
    }
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSError *failure = nil;
    [synthesizer synthesizeEvent:record completion:^(NSError *invokeError) {
      failure = invokeError;
      dispatch_semaphore_signal(done);
    }];
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC)) != 0) {
      MDSetError(error, @"The touch was not delivered in time.");
      return NO;
    }
    if (failure != nil) {
      if (error != NULL) {
        *error = failure;
      }
      return NO;
    }
    return YES;
  } @catch (NSException *exception) {
    MDSetError(error, [NSString stringWithFormat:@"%@: %@", exception.name, exception.reason ?: @""]);
    return NO;
  }
}

+ (BOOL)synthesizeTouchPaths:(NSArray<NSArray<NSValue *> *> *)paths
                     offsets:(NSArray<NSArray<NSNumber *> *> *)offsets
                 orientation:(UIInterfaceOrientation)orientation
                       error:(NSError **)error {
  // The daemon performs one gesture at a time, and refuses another until it has answered for the last.
  if (![self waitUntilDelivered:error]) {
    return NO;
  }
  id<MDSynthesizedEventRecord> record = [self recordForTouchPaths:paths offsets:offsets orientation:orientation error:error];
  if (record == nil) {
    return NO;
  }
  NSTimeInterval length = 0;
  for (NSArray<NSNumber *> *times in offsets) {
    length = MAX(length, times.lastObject.doubleValue);
  }
  return [self send:record lasting:length error:error];
}

/// The call that sends a gesture comes back only when the daemon says it was delivered, about a quarter
/// of a second after the gesture has ended. So it is made on a thread of its own, and waited for here
/// only as long as the gesture itself lasts.
+ (BOOL)send:(id<MDSynthesizedEventRecord>)record lasting:(NSTimeInterval)length error:(NSError **)error {
  static dispatch_queue_t queue;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    queue = dispatch_queue_create("org.kaizosha.mind.Pilot.hands", DISPATCH_QUEUE_SERIAL);
  });
  MDPendingGesture *pending = [MDPendingGesture new];
  pending.done = dispatch_semaphore_create(0);
  dispatch_async(queue, ^{
    NSError *failure = nil;
    if (![self synthesize:record error:&failure]) {
      pending.failure = failure ?: MDError(@"The touch was not delivered.");
    }
    dispatch_semaphore_signal(pending.done);
  });
  // A moment is allowed for it to begin.
  if (dispatch_semaphore_wait(pending.done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)((length + 0.02) * NSEC_PER_SEC))) != 0) {
    MDPending = pending;
    return YES;
  }
  if (pending.failure != nil) {
    if (error != NULL) {
      *error = pending.failure;
    }
    return NO;
  }
  return YES;
}

+ (BOOL)waitUntilDelivered:(NSError **)error {
  MDPendingGesture *pending = MDPending;
  if (pending == nil) {
    return YES;
  }
  MDPending = nil;
  if (dispatch_semaphore_wait(pending.done, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC)) != 0) {
    MDSetError(error, @"The touch was not delivered in time.");
    return NO;
  }
  if (pending.failure != nil) {
    if (error != NULL) {
      *error = pending.failure;
    }
    return NO;
  }
  return YES;
}

+ (nullable id<MDSynthesizedEventRecord>)recordForTouchPaths:(NSArray<NSArray<NSValue *> *> *)paths
                                                     offsets:(NSArray<NSArray<NSNumber *> *> *)offsets
                                                 orientation:(UIInterfaceOrientation)orientation
                                                       error:(NSError **)error {
  Class recordClass = NSClassFromString(@"XCSynthesizedEventRecord");
  Class pathClass = NSClassFromString(@"XCPointerEventPath");
  if (recordClass == Nil || pathClass == Nil) {
    MDSetError(error, @"This Xcode has no XCSynthesizedEventRecord.");
    return nil;
  }
  id<MDSynthesizedEventRecord> record = [(id<MDSynthesizedEventRecord>)[recordClass alloc] initWithName:@"mind touch" interfaceOrientation:orientation];
  for (NSUInteger index = 0; index < paths.count; index++) {
    NSArray<NSValue *> *points = paths[index];
    NSArray<NSNumber *> *times = offsets[index];
    if (points.count < 2 || points.count != times.count) {
      MDSetError(error, @"A touch needs a point to start at and a point to lift at.");
      return nil;
    }
    id<MDPointerEventPath> path = [(id<MDPointerEventPath>)[pathClass alloc] initForTouchAtPoint:points[0].CGPointValue offset:times[0].doubleValue];
    BOOL moved = NO;
    for (NSUInteger step = 1; step < points.count; step++) {
      // A finger that has moved and then rests is told so: left unsaid, the move before is drawn out
      // until the finger lifts, and what was dragged is flung.
      if (!CGPointEqualToPoint(points[step].CGPointValue, points[step - 1].CGPointValue) || moved) {
        [path moveToPoint:points[step].CGPointValue atOffset:times[step].doubleValue];
        moved = YES;
      }
    }
    [path liftUpAtOffset:times.lastObject.doubleValue];
    [record addPointerEventPath:path];
  }
  return record;
}

+ (BOOL)typeText:(NSString *)text typingSpeed:(NSUInteger)speed error:(NSError **)error {
  if (![self waitUntilDelivered:error]) {
    return NO;
  }
  Class recordClass = NSClassFromString(@"XCSynthesizedEventRecord");
  Class pathClass = NSClassFromString(@"XCPointerEventPath");
  if (recordClass == Nil || pathClass == Nil) {
    MDSetError(error, @"This Xcode has no XCSynthesizedEventRecord.");
    return NO;
  }
  id<MDSynthesizedEventRecord> record = [(id<MDSynthesizedEventRecord>)[recordClass alloc] initWithName:@"mind typing" interfaceOrientation:UIInterfaceOrientationPortrait];
  id<MDPointerEventPath> path = [(id<MDPointerEventPath>)[pathClass alloc] initForTextInput];
  [path typeText:text atOffset:0 typingSpeed:speed shouldRedact:NO];
  [record addPointerEventPath:path];
  // Typing is waited for to the end: that it was all delivered is worth knowing before the screen is read.
  return [self synthesize:record error:error];
}

+ (NSData *)screenshotDataWithUTI:(NSString *)uti quality:(double)quality error:(NSError **)error {
  @try {
    Class encodingClass = NSClassFromString(@"XCTImageEncoding");
    id<MDScreen> screen = (id<MDScreen>)XCUIScreen.mainScreen;
    if (encodingClass != Nil && [screen respondsToSelector:@selector(screenshotWithPreferredEncoding:rect:error:)]) {
      id encoding = [(id<MDImageEncoding>)[encodingClass alloc] initWithUniformTypeIdentifier:uti compressionQuality:quality];
      NSError *failure = nil;
      id shot = [screen screenshotWithPreferredEncoding:encoding rect:CGRectNull error:&failure];
      MDScreenshotClassName = NSStringFromClass([shot class]) ?: @"nil";
      NSData *data = nil;
      if ([shot isKindOfClass:NSData.class]) {
        data = shot;
      } else if ([shot respondsToSelector:@selector(internalImage)] && [[shot internalImage] respondsToSelector:@selector(data)]) {
        data = [[shot internalImage] data];
      } else if ([shot respondsToSelector:@selector(data)]) {
        data = [shot data];
      }
      if (data.length > 0) {
        return data;
      }
      if (shot == nil && failure != nil) {
        if (error != NULL) {
          *error = failure;
        }
        return nil;
      }
    }
    // The public way: a PNG, which costs several times as long to make.
    return XCUIScreen.mainScreen.screenshot.PNGRepresentation;
  } @catch (NSException *exception) {
    MDSetError(error, [NSString stringWithFormat:@"%@: %@", exception.name, exception.reason ?: @""]);
    return nil;
  }
}

+ (id<MDAccessibilityInterface>)accessibility {
  id<MDDevice> device = (id<MDDevice>)XCUIDevice.sharedDevice;
  if (![device respondsToSelector:@selector(accessibilityInterface)]) {
    return nil;
  }
  return [device accessibilityInterface];
}

+ (NSArray<NSNumber *> *)activeApplicationPIDs {
  @try {
    id<MDAccessibilityInterface> accessibility = [self accessibility];
    if (![accessibility respondsToSelector:@selector(activeApplications)]) {
      return @[];
    }
    NSMutableArray<NSNumber *> *pids = [NSMutableArray array];
    for (id<MDAccessibilityElement> application in [accessibility activeApplications]) {
      if ([application respondsToSelector:@selector(processIdentifier)]) {
        [pids addObject:@([application processIdentifier])];
      }
    }
    return pids;
  } @catch (NSException *exception) {
    return @[];
  }
}

+ (NSString *)bundleIdentifierForPID:(pid_t)pid {
  static NSMutableDictionary<NSNumber *, NSString *> *known;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    known = [NSMutableDictionary dictionary];
  });
  @synchronized (known) {
    NSString *cached = known[@(pid)];
    if (cached != nil) {
      return cached;
    }
  }
  @try {
    id<MDDaemonProxy> proxy = [self daemonProxy];
    if (proxy == nil) {
      return nil;
    }
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSString *found = nil;
    [proxy _XCT_requestBundleIDForPID:pid reply:^(NSString *bundleID, NSError *failure) {
      found = [bundleID copy];
      dispatch_semaphore_signal(done);
    }];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC));
    if (found.length > 0) {
      @synchronized (known) {
        known[@(pid)] = found;
      }
    }
    return found;
  } @catch (NSException *exception) {
    return nil;
  }
}

+ (id<MDDaemonProxy>)daemonProxy {
  Class sessionClass = NSClassFromString(@"XCTRunnerDaemonSession");
  if (![sessionClass respondsToSelector:@selector(sharedSession)]) {
    return nil;
  }
  return [[(id<MDDaemonSession>)sessionClass sharedSession] daemonProxy];
}

+ (BOOL)launchApplication:(NSString *)bundleID timeout:(NSTimeInterval)timeout error:(NSError **)error {
  @try {
    id<MDDaemonProxy> proxy = [self daemonProxy];
    if (proxy == nil) {
      MDSetError(error, @"There is no session with the test daemon.");
      return NO;
    }
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSError *failure = nil;
    [proxy _XCT_launchApplicationWithBundleID:bundleID arguments:@[] environment:@{} completion:^(NSError *launchError) {
      failure = launchError;
      dispatch_semaphore_signal(done);
    }];
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC))) != 0) {
      MDSetError(error, [NSString stringWithFormat:@"%@ did not open in time.", bundleID]);
      return NO;
    }
    if (failure != nil) {
      if (error != NULL) {
        *error = failure;
      }
      return NO;
    }
    return YES;
  } @catch (NSException *exception) {
    MDSetError(error, [NSString stringWithFormat:@"%@: %@", exception.name, exception.reason ?: @""]);
    return NO;
  }
}

+ (BOOL)openURL:(NSURL *)url timeout:(NSTimeInterval)timeout error:(NSError **)error {
  @try {
    id<MDDaemonProxy> proxy = [self daemonProxy];
    if (proxy == nil) {
      MDSetError(error, @"There is no session with the test daemon.");
      return NO;
    }
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSError *failure = nil;
    __block BOOL opened = NO;
    [proxy _XCT_openDefaultApplicationForURL:url completion:^(BOOL result, NSError *openError) {
      opened = result;
      failure = openError;
      dispatch_semaphore_signal(done);
    }];
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC))) != 0) {
      MDSetError(error, @"Nothing opened that address in time.");
      return NO;
    }
    if (failure != nil || !opened) {
      if (error != NULL) {
        *error = failure ?: MDError(@"No app on this iPhone opens that address.");
      }
      return NO;
    }
    return YES;
  } @catch (NSException *exception) {
    MDSetError(error, [NSString stringWithFormat:@"%@: %@", exception.name, exception.reason ?: @""]);
    return NO;
  }
}

+ (BOOL)askSiri:(NSString *)text timeout:(NSTimeInterval)timeout error:(NSError **)error {
  @try {
    id proxy = [self daemonProxy];
    if (proxy == nil) {
      MDSetError(error, @"There is no session with the test daemon.");
      return NO;
    }
    SEL selector = NSSelectorFromString(@"_XCT_startSiriUIRequestWithText:completion:");
    Protocol *role = NSProtocolFromString(@"XCTMessagingRole_SiriAutomation");
    const char *encoding = role != nil ? _protocol_getMethodTypeEncoding(role, selector, YES, YES) : NULL;
    if (encoding == NULL) {
      MDSetError(error, @"This Xcode's test daemon has no way to ask Siri in words.");
      return NO;
    }
    NSString *shape = @(encoding);
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSError *failure = nil;
    __block BOOL refused = NO;
    if ([shape containsString:@"<v@?B@\"NSError\">"]) {
      [(id<MDSiriAskingFlagged>)proxy _XCT_startSiriUIRequestWithText:text completion:^(BOOL began, NSError *askError) {
        refused = !began;
        failure = askError;
        dispatch_semaphore_signal(done);
      }];
    } else if ([shape containsString:@"<v@?@\"NSError\">"]) {
      [(id<MDSiriAsking>)proxy _XCT_startSiriUIRequestWithText:text completion:^(NSError *askError) {
        failure = askError;
        dispatch_semaphore_signal(done);
      }];
    } else {
      MDSetError(error, [NSString stringWithFormat:@"The test daemon starts Siri in a way the Pilot does not know (%@).", shape]);
      return NO;
    }
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC))) != 0) {
      MDSetError(error, @"Siri did not say in time that it had taken the words. It may have all the same: look at the screen.");
      return NO;
    }
    if (failure != nil) {
      if (error != NULL) {
        *error = failure;
      }
      return NO;
    }
    if (refused) {
      MDSetError(error, @"Siri did not take the words. It may be turned off on this iPhone.");
      return NO;
    }
    return YES;
  } @catch (NSException *exception) {
    MDSetError(error, [NSString stringWithFormat:@"%@: %@", exception.name, exception.reason ?: @""]);
    return NO;
  }
}

+ (id<XCUIElementSnapshot>)snapshotForPID:(pid_t)pid error:(NSError **)error {
  @try {
    id<MDAccessibilityInterface> accessibility = [self accessibility];
    Class elementClass = NSClassFromString(@"XCAccessibilityElement");
    Class snapshotClass = NSClassFromString(@"XCElementSnapshot");
    if (accessibility == nil || elementClass == Nil || ![accessibility respondsToSelector:@selector(requestSnapshotForElement:attributes:parameters:error:)]) {
      MDSetError(error, @"This Xcode has no accessibility snapshot the Pilot knows.");
      return nil;
    }
    id element = [(id<MDAccessibilityElement>)elementClass elementWithProcessIdentifier:pid];
    NSArray *attributes = nil;
    if ([snapshotClass respondsToSelector:@selector(sanitizedElementSnapshotHierarchyAttributesForAttributes:isMacOS:)]) {
      attributes = [(id<MDElementSnapshotClass>)snapshotClass sanitizedElementSnapshotHierarchyAttributesForAttributes:nil isMacOS:NO];
    }
    NSDictionary *parameters = [accessibility respondsToSelector:@selector(defaultParameters)] ? [accessibility defaultParameters] : @{};
    id result = [accessibility requestSnapshotForElement:element attributes:attributes parameters:parameters error:error];
    if (result == nil) {
      return nil;
    }
    if ([result respondsToSelector:@selector(rootElementSnapshot)]) {
      result = [(id<MDSnapshotResult>)result rootElementSnapshot];
    }
    if (![result conformsToProtocol:@protocol(XCUIElementSnapshot)]) {
      MDSetError(error, [NSString stringWithFormat:@"The snapshot came back as %@.", NSStringFromClass([result class])]);
      return nil;
    }
    return result;
  } @catch (NSException *exception) {
    MDSetError(error, [NSString stringWithFormat:@"%@: %@", exception.name, exception.reason ?: @""]);
    return nil;
  }
}

+ (NSString *)snapshotRequest {
  @try {
    id<MDAccessibilityInterface> accessibility = [self accessibility];
    Class snapshotClass = NSClassFromString(@"XCElementSnapshot");
    NSArray *attributes = nil;
    if ([snapshotClass respondsToSelector:@selector(sanitizedElementSnapshotHierarchyAttributesForAttributes:isMacOS:)]) {
      attributes = [(id<MDElementSnapshotClass>)snapshotClass sanitizedElementSnapshotHierarchyAttributesForAttributes:nil isMacOS:NO];
    }
    NSDictionary *parameters = [accessibility respondsToSelector:@selector(defaultParameters)] ? [accessibility defaultParameters] : @{};
    return [NSString stringWithFormat:@"attributes=%@ parameters=%@", [attributes componentsJoinedByString:@","], parameters];
  } @catch (NSException *exception) {
    return exception.reason ?: @"-";
  }
}

+ (void)started {
  atomic_store(&MDDidStart, true);
}

+ (NSString *)diagnostics {
  id<MDDevice> device = (id<MDDevice>)XCUIDevice.sharedDevice;
  NSString *synthesizer = [device respondsToSelector:@selector(eventSynthesizer)] ? NSStringFromClass([[device eventSynthesizer] class]) : @"-";
  NSString *accessibility = NSStringFromClass([[self accessibility] class]) ?: @"-";
  BOOL record = [NSClassFromString(@"XCSynthesizedEventRecord") instancesRespondToSelector:@selector(synthesizeWithError:)];
  return [NSString stringWithFormat:@"synthesizer=%@ accessibility=%@ recordSynthesizes=%d screenshot=%@", synthesizer, accessibility, record, MDScreenshotClassName];
}

@end

#pragma mark - Leaving, so as to be started afresh

// Opening this app is what starts the Pilot: Apple's test tools find the test inside and run it. Now and
// then they never come to it. The process then sits there with an empty window in front, answering
// nothing, and mind cannot open what is already open. A new process nearly always starts, so one that
// has not started in ten seconds puts mind back in front, which may open it again, and leaves.

#if !TARGET_OS_SIMULATOR

static void MDJot(NSString *line) {
  NSURL *folder = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
  if (folder == nil) {
    return;
  }
  NSString *path = [folder URLByAppendingPathComponent:@"diary.txt"].path;
  NSDateFormatter *clock = [NSDateFormatter new];
  clock.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  clock.dateFormat = @"HH:mm:ss";
  NSData *entry = [[NSString stringWithFormat:@"%@ %@\n", [clock stringFromDate:NSDate.date], line] dataUsingEncoding:NSUTF8StringEncoding];
  NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
  if (handle == nil) {
    [entry writeToFile:path atomically:YES];
    return;
  }
  @try {
    [handle seekToEndOfFile];
    [handle writeData:entry];
    [handle closeFile];
  } @catch (NSException *exception) {
  }
}

/// Opens an app the way one app in front may open another, with no test tools needed.
static BOOL MDOpenPlainly(NSString *bundleID) {
  Class kind = NSClassFromString(@"LSApplicationWorkspace");
  SEL shared = NSSelectorFromString(@"defaultWorkspace");
  SEL opening = NSSelectorFromString(@"openApplicationWithBundleID:");
  if (kind == Nil || ![kind respondsToSelector:shared]) {
    return NO;
  }
  id workspace = ((id (*)(id, SEL))objc_msgSend)(kind, shared);
  if (![workspace respondsToSelector:opening]) {
    return NO;
  }
  return ((BOOL (*)(id, SEL, NSString *))objc_msgSend)(workspace, opening, bundleID);
}

__attribute__((constructor)) static void MDWatchTheStart(void) {
  NSDictionary<NSString *, NSString *> *environment = NSProcessInfo.processInfo.environment;
  // Started from a Mac, the first run can wait for the person to type the passcode that allows automation,
  // and a run under Xcode waits for Xcode. Both are given all the time they need.
  if ([environment[@"MIND_PILOT_PATIENT"] isEqualToString:@"1"] || environment[@"XCTestConfigurationFilePath"] != nil
      || environment[@"XCTestSessionIdentifier"] != nil) {
    return;
  }
  dispatch_queue_t queue = dispatch_get_global_queue(QOS_CLASS_UTILITY, 0);
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), queue, ^{
    if (atomic_load(&MDDidStart)) {
      return;
    }
    NSString *own = NSBundle.mainBundle.bundleIdentifier ?: @"";
    NSString *ending = @".Pilot.xctrunner";
    NSString *app = [own hasSuffix:ending] ? [own substringToIndex:own.length - ending.length] : @"org.kaizosha.mind";
    BOOL opened = MDOpenPlainly(app);
    MDJot([NSString stringWithFormat:@"the test tools did not come to the Pilot in 10 s; %@, and leaving so as to be opened afresh",
           opened ? @"mind is put back in front" : @"mind could not be put back in front"]);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), queue, ^{
      exit(0);
    });
  });
}

#endif
