#import "TrustedCallerApplicationNotifications.h"
#import "TrustedCallerSdkClient.h"
#import "TrustedCallerIncomingDiagnostics.h"

@interface TrustedCallerApplicationNotifications ()
@property(nonatomic, strong) TrustedCallerIncomingSession *incoming;
@property(nonatomic, strong) TrustedCallerPushRegistration *registration;
@property(nonatomic) NSUInteger consumer;
@property(nonatomic) BOOL started;
@property(nonatomic) BOOL accepting;
@property(nonatomic) BOOL unclaimedConsumer;
@end

@implementation TrustedCallerApplicationNotifications
+ (instancetype)shared {
    static TrustedCallerApplicationNotifications *notifications;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        TrustedCallerIncomingSession *incoming = [[TrustedCallerIncomingSession alloc]
            initWithBootstrap:^(void (^completion)(BOOL)) {
                [TrustedCallerSdkClient.sharedClient initializeWithCompletion:completion];
            } parse:^(TrustedCallerIncomingPayload *payload, void (^completion)(NSInteger, id)) {
                [TrustedCallerSdkClient.sharedClient verifyIncomingPayload:payload completion:completion];
            }];
        notifications = [[self alloc] initWithIncoming:incoming
            registration:TrustedCallerPushRegistration.sharedRegistration];
    });
    return notifications;
}
- (instancetype)initWithIncoming:(TrustedCallerIncomingSession *)incoming
                   registration:(TrustedCallerPushRegistration *)registration {
    if ((self = [super init])) { _incoming = incoming; _registration = registration; }
    return self;
}
- (void)start {
    NSAssert(NSThread.isMainThread, @"Application notifications start on main thread");
    if (self.started) return;
    self.started = YES;
    if (!self.consumer) {
        // Reserve through the real registration owner; the first engine claims
        // this generation without resetting the original single-candidate inbox.
        self.consumer = [self.registration attachConsumer];
        self.unclaimedConsumer = YES;
        self.accepting = YES;
        [TrustedCallerIncomingDiagnostics.shared attachConsumer:self.consumer];
        [self.incoming attachConsumer:self.consumer];
    }
    [self.registration requestStartupAuthorization];
}
- (NSUInteger)attachConsumer {
    NSAssert(NSThread.isMainThread, @"Engine consumers attach on main thread");
    if (self.unclaimedConsumer) {
        self.unclaimedConsumer = NO;
        return self.consumer;
    }
    self.consumer = [self.registration attachConsumer];
    self.accepting = YES;
    [TrustedCallerIncomingDiagnostics.shared attachConsumer:self.consumer];
    [self.incoming attachConsumer:self.consumer];
    return self.consumer;
}
- (void)detachConsumer:(NSUInteger)consumer {
    if (consumer != self.consumer) return;
    self.accepting = NO;
    [self.registration detachConsumer:consumer];
    [self.incoming attachConsumer:consumer + 1];
}
- (void)receivedDeviceToken:(NSData *)token {
    [self.registration receivedDeviceToken:token];
}
- (void)receivedRegistrationError:(NSError *)error {
    [self.registration receivedRegistrationError:error];
}
- (BOOL)receiveUserInfo:(NSDictionary *)userInfo completion:(void (^)(BOOL))completion {
    if (!self.accepting) return NO;
    return [self.incoming receiveUserInfo:userInfo now:NSDate.date.timeIntervalSince1970
        consumer:self.consumer completion:completion];
}
@end
