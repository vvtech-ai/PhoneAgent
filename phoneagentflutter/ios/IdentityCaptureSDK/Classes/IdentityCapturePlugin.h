#import <Flutter/Flutter.h>
#import <UIKit/UIKit.h>

typedef void (^IdentityCapturePresentationRestoration)(void);
typedef IdentityCapturePresentationRestoration _Nullable
    (^IdentityCapturePresentationRestorer)(UIWindow * _Nonnull window);

@interface IdentityCapturePlugin : NSObject <FlutterPlugin, FlutterSceneLifeCycleDelegate>
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar
                        host:(UIViewController * _Nullable)host NS_SWIFT_NAME(register(with:host:));
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> * _Nonnull)registrar
        presentationRestorer:(IdentityCapturePresentationRestorer _Nonnull)restorer
    NS_SWIFT_NAME(register(with:presentationRestorer:));
@end
