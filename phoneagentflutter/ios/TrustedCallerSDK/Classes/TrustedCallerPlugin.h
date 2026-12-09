#import <Flutter/Flutter.h>

NS_ASSUME_NONNULL_BEGIN
@interface TrustedCallerPlugin : NSObject <FlutterPlugin, FlutterSceneLifeCycleDelegate>
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar host:(nullable UIViewController *)host;
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar
    settingsGeometryDidChange:(void (^)(UIWindow *window))didChange
    NS_SWIFT_NAME(register(with:settingsGeometryDidChange:));
+ (BOOL)isSettingsPresentation:(UIViewController *)controller;
// Process callbacks remain available before the first Flutter engine/scene exists.
+ (void)startApplicationNotificationsWithProvider:(NSObject<FlutterAppLifeCycleProvider> *)provider
    launchOptions:(nullable NSDictionary *)launchOptions NS_SWIFT_NAME(startApplicationNotifications(with:launchOptions:));
+ (void)installNotificationRelay;
+ (void)setActivityReportObserver:(nullable void (^)(NSDictionary * _Nullable report))observer;
+ (void)recordIncomingStage:(NSString *)stage code:(NSString *)code result:(NSString *)result;
+ (BOOL)reopenIncomingNotification:(NSDictionary *)userInfo;
+ (BOOL)handleTrustedIdentityURL:(NSURL *)url;
@end
NS_ASSUME_NONNULL_END
