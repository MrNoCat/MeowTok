// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Runs `block` inside an Objective-C @try/@catch so fatal UIKit / BackgroundTasks / UserNotifications
/// NSExceptions (e.g. rewritten bundle ID or stripped BGTaskSchedulerPermittedIdentifiers after sideloading)
/// can never crash the app on launch. Returns nil on success, or the exception description if caught.
NSString * _Nullable ct_try_objc(NS_NOESCAPE void (^block)(void));

NS_ASSUME_NONNULL_END
