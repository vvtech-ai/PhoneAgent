#import <Foundation/Foundation.h>
#import "TrustedCallerIncomingSession.h"
#import "TrustedCallerPushRegistration.h"

NS_ASSUME_NONNULL_BEGIN
/// Process-owned notification boundary, available before a Flutter scene/engine.
@interface TrustedCallerApplicationNotifications : NSObject
+ (instancetype)shared;
- (instancetype)initWithIncoming:(TrustedCallerIncomingSession *)incoming
                   registration:(TrustedCallerPushRegistration *)registration;
@property(nonatomic, strong, readonly) TrustedCallerIncomingSession *incoming;
@property(nonatomic, readonly) NSUInteger consumer;
- (void)start;
- (NSUInteger)attachConsumer;
- (void)detachConsumer:(NSUInteger)consumer;
- (void)receivedDeviceToken:(NSData *)token;
- (void)receivedRegistrationError:(NSError *)error;
- (BOOL)receiveUserInfo:(NSDictionary *)userInfo completion:(void (^)(BOOL verified))completion;
@end
NS_ASSUME_NONNULL_END
