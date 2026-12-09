#import "TrustedCallerPlugin.h"
#import "TrustedCallerSDKAvailability.h"
#import "TrustedCallerSettingsSurface.h"
#import "TrustedCallerPushRegistration.h"
#import "TrustedCallerIncomingSession.h"
#import "TrustedCallerSdkClient.h"
#import "TrustedCallerNotificationRelay.h"
#import "TrustedCallerSystemCallObserver.h"
#import "TrustedCallerIdentityLink.h"
#import "TrustedCallerIncomingDiagnostics.h"
#import "TrustedCallerApplicationNotifications.h"
static TrustedCallerIncomingSession *latestIncoming;
static NSUInteger latestConsumer;
static TrustedIncomingReport activityReportObserver;

// Register before engine creation, using Flutter's existing application
// dispatcher so unhandled notifications still reach other legitimate delegates.
@interface TrustedCallerProcessNotificationDelegate : NSObject <FlutterApplicationLifeCycleDelegate>
@end
@implementation TrustedCallerProcessNotificationDelegate
- (void)application:(UIApplication *)application didRegisterForRemoteNotificationsWithDeviceToken:(NSData *)token {
    [TrustedCallerApplicationNotifications.shared receivedDeviceToken:token];
}
- (void)application:(UIApplication *)application didFailToRegisterForRemoteNotificationsWithError:(NSError *)error {
    [TrustedCallerApplicationNotifications.shared receivedRegistrationError:error];
}
- (BOOL)application:(UIApplication *)application didReceiveRemoteNotification:(NSDictionary *)userInfo
    fetchCompletionHandler:(void (^)(UIBackgroundFetchResult))completionHandler {
    [TrustedCallerPlugin recordIncomingStage:@"incomingReceive" code:@"IOS_PUSH_BACKGROUND" result:@"received"];
    return [TrustedCallerApplicationNotifications.shared receiveUserInfo:userInfo completion:^(BOOL verified) {
        completionHandler(verified ? UIBackgroundFetchResultNewData : UIBackgroundFetchResultNoData);
    }];
}
@end

@interface TrustedCallerPlugin () <FlutterStreamHandler>
@property (nonatomic, strong) TrustedCallerSettingsSurface *surface;
@property (nonatomic, strong) NSObject<FlutterPluginRegistrar> *registrar;
@property (nonatomic, weak) UIViewController *initialHost;
@property (nonatomic) NSUInteger accountConsumer;
@property (nonatomic, strong) TrustedCallerIncomingSession *incoming;
@property (nonatomic, strong) TrustedCallerSystemCallObserver *callObserver;
@end
@implementation TrustedCallerPlugin
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
    [self registerWithRegistrar:registrar host:nil];
}
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar host:(UIViewController *)host {
    [self registerWithRegistrar:registrar host:host settingsGeometryDidChange:nil];
}
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar settingsGeometryDidChange:(void (^)(UIWindow *))didChange {
    [self registerWithRegistrar:registrar host:nil settingsGeometryDidChange:didChange];
}
+ (BOOL)isSettingsPresentation:(UIViewController *)controller {
    return [TrustedCallerSettingsSurface isSettingsPresentation:controller];
}
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar host:(UIViewController *)host
    settingsGeometryDidChange:(void (^)(UIWindow *))didChange {
    FlutterMethodChannel *channel = [FlutterMethodChannel
        methodChannelWithName:@"phone_agent/trusted_caller" binaryMessenger:registrar.messenger];
    TrustedCallerPlugin *plugin = [[self alloc] init];
    plugin.registrar = registrar;
    plugin.initialHost = host;
    plugin.surface = [[TrustedCallerSettingsSurface alloc] initWithHost:host];
    plugin.surface.geometryDidChange = didChange;
    [plugin.surface configureIdentityOverlayWithMessenger:registrar.messenger];
    [registrar addMethodCallDelegate:plugin channel:channel];
    plugin.accountConsumer = [TrustedCallerApplicationNotifications.shared attachConsumer];
    [TrustedCallerIncomingDiagnostics.shared attachConsumer:plugin.accountConsumer];
    TrustedCallerIncomingSession *incoming = TrustedCallerApplicationNotifications.shared.incoming;
    plugin.incoming = incoming;
    latestIncoming = incoming;
    latestConsumer = plugin.accountConsumer;
    [incoming setLifecycleListener:activityReportObserver forKey:@"activity" consumer:latestConsumer];
    plugin.callObserver = [[TrustedCallerSystemCallObserver alloc] initWithSession:incoming consumer:plugin.accountConsumer];
    __weak TrustedCallerPlugin *weakPlugin = plugin;
    [TrustedCallerNotificationRelay.sharedRelay attachConsumer:plugin.accountConsumer receive:^BOOL(NSDictionary *userInfo) {
        TrustedCallerPlugin *current = weakPlugin;
        if (!current) return NO;
        return [current.incoming receiveUserInfo:userInfo now:NSDate.date.timeIntervalSince1970
            consumer:current.accountConsumer completion:^(BOOL verified) {}];
    }];
    FlutterEventChannel *events = [FlutterEventChannel
        eventChannelWithName:@"phone_agent/trusted_caller_incoming" binaryMessenger:registrar.messenger];
    [events setStreamHandler:plugin];
    [registrar addSceneDelegate:plugin];
    [registrar publish:plugin];
}
- (void)handleMethodCall:(FlutterMethodCall *)call result:(FlutterResult)result {
    if ([call.method isEqual:@"incomingEventsAvailable"]) {
        NSDictionary *arguments = [call.arguments isKindOfClass:NSDictionary.class] ? call.arguments : nil;
        BOOL available = [arguments[@"environment"] isEqual:TrustedCallerSDKAvailability.sdkEnvironment] &&
            TrustedCallerSDKAvailability.isDeviceSDKLinked;
        result(available ? @YES : @NO);
        return;
    }
    if ([call.method isEqual:@"updateAccount"]) {
        if (![TrustedCallerPushRegistration.sharedRegistration isCurrentConsumer:self.accountConsumer]) {
            result([FlutterError errorWithCode:@"SDK_ACCOUNT_INVALID" message:@"Invalid SDK account" details:nil]);
            return;
        }
        NSDictionary *request = [TrustedCallerSurfaceOwner accountRequestFromArguments:call.arguments
            expectedEnvironment:TrustedCallerSDKAvailability.sdkEnvironment];
        if (!request) {
            result([FlutterError errorWithCode:@"SDK_ACCOUNT_INVALID" message:@"Invalid SDK account" details:nil]);
            return;
        }
        NSDictionary *metadata = request[@"owner"] == NSNull.null ? nil : request[@"owner"];
        [self.surface updateAccount:metadata];
        [TrustedCallerPushRegistration.sharedRegistration updateOwner:metadata consumer:self.accountConsumer];
        [self.incoming updateOwner:metadata consumer:self.accountConsumer];
        result(nil);
        return;
    }
    if (![@[@"prepare", @"readStatus", @"markIntroductionSeen", @"openSettings", @"releaseSurface"]
            containsObject:call.method]) { result(FlutterMethodNotImplemented); return; }
    if (![call.method isEqual:@"releaseSurface"] &&
        ![TrustedCallerPushRegistration.sharedRegistration isCurrentConsumer:self.accountConsumer]) {
        result([FlutterError errorWithCode:@"SDK_ACCOUNT_INVALID" message:@"Invalid SDK account" details:nil]);
        return;
    }
    TrustedCallerSurfaceOwner *owner = [TrustedCallerSurfaceOwner ownerFromArguments:call.arguments];
    if (!owner || ![owner.metadata[@"environment"] isEqual:TrustedCallerSDKAvailability.sdkEnvironment]) {
        result([FlutterError errorWithCode:@"SDK_SURFACE_INVALID" message:@"Invalid SDK surface" details:nil]);
        return;
    }
    TrustedCallerSurfaceReply reply = ^(NSDictionary *report, NSString *error) {
        if (error) result([FlutterError errorWithCode:error message:@"SDK surface is unavailable" details:nil]);
        else result(report);
    };
    if ([call.method isEqualToString:@"prepare"]) {
        [self.surface prepare:owner linked:TrustedCallerSDKAvailability.isDeviceSDKLinked reply:reply];
    } else if ([call.method isEqualToString:@"readStatus"]) {
        [self.surface readStatus:owner reply:reply];
    } else if ([call.method isEqualToString:@"markIntroductionSeen"]) {
        [self.surface markIntroductionSeen:owner reply:reply];
    } else if ([call.method isEqualToString:@"openSettings"]) {
        [TrustedCallerPushRegistration.sharedRegistration retryForOwner:owner.metadata];
        // Registration may precede the scene's root view controller.
        [self.surface updateHost:self.registrar ? self.registrar.viewController : self.initialHost];
        [self.surface openSettings:owner reply:reply];
    } else {
        [self.surface releaseSurface:owner];
        result(nil);
    }
}
+ (void)startApplicationNotificationsWithProvider:(NSObject<FlutterAppLifeCycleProvider> *)provider
    launchOptions:(NSDictionary *)launchOptions {
    NSAssert(NSThread.isMainThread, @"Application notifications start on main thread");
    static TrustedCallerProcessNotificationDelegate *delegate;
    static __weak NSObject<FlutterAppLifeCycleProvider> *registeredProvider;
    if (!delegate) delegate = [TrustedCallerProcessNotificationDelegate new];
    if (registeredProvider != provider) {
        [provider addApplicationLifeCycleDelegate:delegate];
        registeredProvider = provider;
    }
    [TrustedCallerApplicationNotifications.shared start];
    id payload = launchOptions[UIApplicationLaunchOptionsRemoteNotificationKey];
    if ([payload isKindOfClass:NSDictionary.class]) {
        [self recordIncomingStage:@"incomingReceive" code:@"IOS_PUSH_COLD" result:@"received"];
        [TrustedCallerApplicationNotifications.shared receiveUserInfo:payload completion:^(BOOL verified) {}];
    }
}
- (BOOL)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session
    options:(UISceneConnectionOptions *)options {
    BOOL handled = NO;
    if (options.notificationResponse) {
        NSDictionary *payload = options.notificationResponse.notification.request.content.userInfo;
        [TrustedCallerPlugin recordIncomingStage:@"incomingReceive" code:@"IOS_PUSH_COLD" result:@"received"];
        handled = [self.incoming receiveUserInfo:payload now:NSDate.date.timeIntervalSince1970
            consumer:self.accountConsumer completion:^(BOOL verified) {}];
    }
    for (UIOpenURLContext *context in options.URLContexts) {
        if ([TrustedCallerPlugin handleTrustedIdentityURL:context.URL]) handled = YES;
    }
    return handled;
}
- (BOOL)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)contexts {
    BOOL handled = NO;
    for (UIOpenURLContext *context in contexts) {
        if ([TrustedCallerPlugin handleTrustedIdentityURL:context.URL]) handled = YES;
    }
    return handled;
}
- (void)sceneDidDisconnect:(UIScene *)scene {
    [self.surface close];
    [self.surface updateHost:nil];
}
- (void)sceneDidBecomeActive:(UIScene *)scene {
    [TrustedCallerNotificationRelay.sharedRelay install];
}
+ (void)recordIncomingStage:(NSString *)stage code:(NSString *)code result:(NSString *)result {
    [TrustedCallerIncomingDiagnostics.shared recordStage:stage code:code result:result];
}
+ (void)installNotificationRelay { [TrustedCallerNotificationRelay.sharedRelay install]; }
+ (void)setActivityReportObserver:(void (^)(NSDictionary *))observer {
    activityReportObserver = [observer copy];
    [latestIncoming setLifecycleListener:activityReportObserver forKey:@"activity" consumer:latestConsumer];
}
+ (BOOL)reopenIncomingNotification:(NSDictionary *)userInfo {
    return [latestIncoming reopenNotification:userInfo consumer:latestConsumer];
}
+ (BOOL)handleTrustedIdentityURL:(NSURL *)url {
    NSString *eventId = TrustedCallerEventIdFromURL(url);
    return eventId && [latestIncoming requestPresentationForEventId:eventId consumer:latestConsumer now:NSDate.date.timeIntervalSince1970];
}
- (FlutterError *)onListenWithArguments:(id)arguments eventSink:(FlutterEventSink)events {
    [TrustedCallerIncomingDiagnostics.shared listen:events consumer:self.accountConsumer];
    [TrustedCallerPushRegistration.sharedRegistration recordBindingSnapshotForConsumer:self.accountConsumer];
    [self.incoming listen:^(NSDictionary *report) {
        if (!report) { events(nil); return; }
        NSMutableDictionary *value = report.mutableCopy;
        NSMutableDictionary *identity = [report[@"identity"] mutableCopy];
        NSData *image = identity[@"avatarData"];
        if ([image isKindOfClass:NSData.class]) identity[@"avatarData"] = [FlutterStandardTypedData typedDataWithBytes:image];
        value[@"identity"] = identity;
        events(value);
    } consumer:self.accountConsumer];
    return nil;
}
- (FlutterError *)onCancelWithArguments:(id)arguments {
    [TrustedCallerIncomingDiagnostics.shared listen:nil consumer:self.accountConsumer];
    [self.incoming cancelListener:self.accountConsumer];
    return nil;
}
- (void)detachFromEngineForRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
    self.registrar = nil;
    self.initialHost = nil;
    [self.callObserver stop];
    [self.surface close];
    [TrustedCallerApplicationNotifications.shared detachConsumer:self.accountConsumer];
    [TrustedCallerNotificationRelay.sharedRelay detachConsumer:self.accountConsumer];
}
@end
