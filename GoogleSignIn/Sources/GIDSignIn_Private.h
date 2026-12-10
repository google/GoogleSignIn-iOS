/*
 * Copyright 2021 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *      http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

#import <TargetConditionals.h>

#import "GoogleSignIn/Sources/Public/GoogleSignIn/GIDSignIn.h"

#if __has_include(<UIKit/UIKit.h>)
#import <UIKit/UIKit.h>
#elif __has_include(<AppKit/AppKit.h>)
#import <AppKit/AppKit.h>
#endif

#import "GoogleSignIn/Sources/GIDBundle/API/GIDBundle.h"

NS_ASSUME_NONNULL_BEGIN

@class GIDGoogleUser;
@class GIDSignInInternalOptions;
@class GIDAppCheck;
@class GIDAuthStateMigration;
@class GIDEMMSupport;
@protocol OIDAuthorizationServiceIOSProtocol;
@protocol OIDAuthorizationServiceMacProtocol;
@protocol GTMAuthSessionStore;
@protocol GTMSessionFetcherServiceProtocol;

/// User preference key to detect fresh install of the app.
extern NSString *const kAppHasRunBeforeKey;

/// Represents a completion block that takes a `GIDSignInResult` on success or an error if the
/// operation was unsuccessful.
typedef void (^GIDSignInCompletion)(GIDSignInResult *_Nullable signInResult,
                                    NSError *_Nullable error);

/// Represents a completion block that takes an error if the operation was unsuccessful.
typedef void (^GIDDisconnectCompletion)(NSError *_Nullable error);

// Private |GIDSignIn| methods that are used internally in this SDK and other Google SDKs.
@interface GIDSignIn ()

/// Redeclare |currentUser| as readwrite for internal use.
@property(nonatomic, readwrite, nullable) GIDGoogleUser *currentUser;

/// Creates an instance with the store for the signed-in `GTMAuthSession`.
- (instancetype)initWithKeychainStore:(id<GTMAuthSessionStore>)keychainStore
            authStateMigrationService:(GIDAuthStateMigration *)authStateMigrationService;

#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST
/// Creates an instance with the store for the signed-in `GTMAuthSession` and the
/// `GIDAppCheck` to use.
- (instancetype)initWithKeychainStore:(id<GTMAuthSessionStore>)keychainStore
            authStateMigrationService:(GIDAuthStateMigration *)authStateMigrationService
                             appCheck:(GIDAppCheck *)appCheck
API_AVAILABLE(ios(14));
#endif // TARGET_OS_IOS || !TARGET_OS_MACCATALYST

/// Creates an instance with the store for the signed-in `GTMAuthSession`, the migration service,
/// the bundle whose Info.plist supplies the configuration and URL schemes, and the user defaults
/// that record whether the app has run before, using a new `OIDAuthorizationService` and the
/// default fetcher.
- (instancetype)initWithKeychainStore:(id<GTMAuthSessionStore>)keychainStore
            authStateMigrationService:(GIDAuthStateMigration *)authStateMigrationService
                               bundle:(id<GIDBundle>)bundle
                         userDefaults:(NSUserDefaults *)userDefaults;

#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST
/// Same as above, also taking the `GIDAppCheck` to use.
- (instancetype)initWithKeychainStore:(id<GTMAuthSessionStore>)keychainStore
            authStateMigrationService:(GIDAuthStateMigration *)authStateMigrationService
                             appCheck:(GIDAppCheck *)appCheck
                               bundle:(id<GIDBundle>)bundle
                         userDefaults:(NSUserDefaults *)userDefaults
API_AVAILABLE(ios(14));
#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST

/// Creates an instance with every collaborator: the auth session store, the migration service,
/// the bundle whose Info.plist supplies the configuration, the user defaults that record whether
/// the app has run before, the AppAuth service that presents authorization requests and performs
/// token requests, and the fetcher service for the SDK's own HTTPS requests (nil uses
/// `+[GTMSessionFetcher fetcherWithRequest:]`). The designated initializer; the other
/// initializers call through to it.
///
/// `bundle` must describe the running app. The OS delivers sign-in callbacks to the URL schemes
/// declared in the main bundle's Info.plist, and `-signInWithOptions:` raises
/// `NSInvalidArgumentException` when the bundle it is given does not declare them. Production code
/// passes `NSBundle.mainBundle`; anything else is for tests only.
- (instancetype)initWithKeychainStore:(id<GTMAuthSessionStore>)keychainStore
            authStateMigrationService:(GIDAuthStateMigration *)authStateMigrationService
                               bundle:(id<GIDBundle>)bundle
                         userDefaults:(NSUserDefaults *)userDefaults
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
                 authorizationService:(id<OIDAuthorizationServiceIOSProtocol>)authorizationService
#elif TARGET_OS_OSX
                 authorizationService:(id<OIDAuthorizationServiceMacProtocol>)authorizationService
#endif // TARGET_OS_OSX
                       fetcherService:(nullable id<GTMSessionFetcherServiceProtocol>)fetcherService
    NS_DESIGNATED_INITIALIZER;

#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST
/// Same as above, also taking the `GIDAppCheck` and the `GIDEMMSupport` to use. Pass a nil
/// `appCheck` only if App Check is never configured: `-configureWithCompletion:` would never
/// call back.
- (instancetype)initWithKeychainStore:(id<GTMAuthSessionStore>)keychainStore
            authStateMigrationService:(GIDAuthStateMigration *)authStateMigrationService
                             appCheck:(nullable GIDAppCheck *)appCheck
                           emmSupport:(GIDEMMSupport *)emmSupport
                               bundle:(id<GIDBundle>)bundle
                         userDefaults:(NSUserDefaults *)userDefaults
                 authorizationService:(id<OIDAuthorizationServiceIOSProtocol>)authorizationService
                       fetcherService:(nullable id<GTMSessionFetcherServiceProtocol>)fetcherService
API_AVAILABLE(ios(14));
#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST

/// Authenticates with extra options.
- (void)signInWithOptions:(GIDSignInInternalOptions *)options;

/// Restores a previously authenticated user from the keychain synchronously without refreshing
/// the access token or making a userinfo request.
/// 
/// The currentUser.profile will be nil unless the profile data can be extracted from the ID token.
///
/// @return NO if there is no user restored from the keychain.
- (BOOL)restorePreviousSignInNoRefresh;

#if TARGET_OS_IOS || TARGET_OS_MACCATALYST

/// Starts an interactive consent flow on iOS to add scopes to the current user's grants.
///
/// The completion will be called at the end of this process.  If successful, a `GIDSignInResult`
/// instance will be returned reflecting the new scopes and saved sign-in state will be updated.
///
/// @param scopes The scopes to ask the user to consent to.
/// @param presentingViewController The view controller used to present `SFSafariViewController` on
///     iOS 9 and 10 and to supply `presentationContextProvider` for `ASWebAuthenticationSession` on
///     iOS 13+.
/// @param completion The block that is called on completion.  This block will be called asynchronously
///     on the main queue.
- (void)addScopes:(NSArray<NSString *> *)scopes
    presentingViewController:(UIViewController *)presentingViewController
                  completion:(nullable GIDSignInCompletion)completion
    NS_EXTENSION_UNAVAILABLE("The add scopes flow is not supported in App Extensions.");

/// Starts the consent flow of `-addScopes:presentingViewController:completion:` if `user` is the
/// `currentUser`. Otherwise no flow starts, and `completion` is called asynchronously on the main
/// queue with a `kGIDSignInErrorCodeMismatchWithCurrentUser` error.
///
/// @param scopes The scopes to ask the user to consent to.
/// @param user The user whose grants the scopes are added to.
/// @param presentingViewController The view controller that presents the consent flow.
/// @param completion The block that is called on completion. This block will be called
///     asynchronously on the main queue.
- (void)addScopes:(NSArray<NSString *> *)scopes
                     forUser:(GIDGoogleUser *)user
    presentingViewController:(UIViewController *)presentingViewController
                  completion:(nullable GIDSignInCompletion)completion
    NS_EXTENSION_UNAVAILABLE("The add scopes flow is not supported in App Extensions.");

#elif TARGET_OS_OSX

/// Starts an interactive consent flow on macOS to add scopes to the current user's grants.
///
/// The completion will be called at the end of this process.  If successful, a `GIDSignInResult`
/// instance will be returned reflecting the new scopes and saved sign-in state will be updated.
///
/// @param scopes An array of scopes to ask the user to consent to.
/// @param presentingWindow The window used to supply `presentationContextProvider` for
///     `ASWebAuthenticationSession`.
/// @param completion The block that is called on completion.  This block will be called asynchronously
///     on the main queue.
- (void)addScopes:(NSArray<NSString *> *)scopes
    presentingWindow:(NSWindow *)presentingWindow
          completion:(nullable GIDSignInCompletion)completion;

/// Starts the consent flow of `-addScopes:presentingWindow:completion:` if `user` is the
/// `currentUser`. Otherwise no flow starts, and `completion` is called asynchronously on the main
/// queue with a `kGIDSignInErrorCodeMismatchWithCurrentUser` error.
///
/// @param scopes The scopes to ask the user to consent to.
/// @param user The user whose grants the scopes are added to.
/// @param presentingWindow The window that presents the consent flow.
/// @param completion The block that is called on completion. This block will be called
///     asynchronously on the main queue.
- (void)addScopes:(NSArray<NSString *> *)scopes
             forUser:(GIDGoogleUser *)user
    presentingWindow:(NSWindow *)presentingWindow
          completion:(nullable GIDSignInCompletion)completion;

#endif

@end

NS_ASSUME_NONNULL_END
