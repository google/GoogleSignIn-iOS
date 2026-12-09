// Copyright 2021 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
#import <TargetConditionals.h>

#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
#import <UIKit/UIKit.h>
#elif TARGET_OS_OSX
#import <AppKit/AppKit.h>
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST

#import <SafariServices/SafariServices.h>

#import <XCTest/XCTest.h>

// Test module imports
@import GoogleSignIn;

@import GTMAppAuth;

#import "GoogleSignIn/Sources/GIDEMMSupport.h"
#import "GoogleSignIn/Sources/GIDGoogleUser_Private.h"
#import "GoogleSignIn/Sources/GIDSignIn_Private.h"
#import "GoogleSignIn/Sources/GIDSignInPreferences.h"
#import "GoogleSignIn/Sources/GIDClaimsInternalOptions.h"

#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST
@import AppCheckCore;
#import "GoogleSignIn/Sources/GIDAppCheck/Implementations/GIDAppCheck.h"
#import "GoogleSignIn/Sources/GIDAppCheck/Implementations/Fake/GIDAppCheckProviderFake.h"
#import "GoogleSignIn/Sources/GIDEMMErrorHandler.h"
#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST

#import "GoogleSignIn/Sources/GIDAuthStateMigration/Fake/GIDFakeAuthStateMigration.h"
#import "GoogleSignIn/Tests/Unit/GIDFakeFetcher.h"
#import "GoogleSignIn/Tests/Unit/GIDFakeFetcherService.h"
#import "GoogleSignIn/Tests/Unit/GIDFakeMainBundle.h"
#import "GoogleSignIn/Tests/Unit/OIDAuthState+Testing.h"
#import "GoogleSignIn/Tests/Unit/OIDAuthorizationRequest+Testing.h"
#import "GoogleSignIn/Tests/Unit/OIDAuthorizationResponse+Testing.h"
#import "GoogleSignIn/Tests/Unit/OIDTokenRequest+Testing.h"
#import "GoogleSignIn/Tests/Unit/OIDTokenResponse+Testing.h"

#ifdef SWIFT_PACKAGE
@import AppAuth;
@import AppAuthTestHelpers;
@import GTMAppAuthTestHelpers;
@import GTMSessionFetcherCore;
@import OCMock;
#else
#import <AppAuth/OIDAuthState.h>
#import <AppAuth/OIDAuthorizationRequest.h>
#import <AppAuth/OIDAuthorizationResponse.h>
#import <AppAuth/OIDAuthorizationService.h>
#import <AppAuth/OIDError.h>
#import <AppAuth/OIDFakeAuthorizationService.h>
#import <AppAuth/OIDGrantTypes.h>
#import <AppAuth/OIDTokenRequest.h>
#import <AppAuth/OIDTokenResponse.h>
#import <AppAuth/OIDURLQueryComponent.h>

#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
#import <AppAuth/OIDAuthorizationService+IOS.h>
#elif TARGET_OS_OSX
#import <AppAuth/OIDAuthorizationService+Mac.h>
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST

// GTMAuthSessionStoreFake is only available through the GTMAppAuthTestHelpers SwiftPM product.
#import <GTMSessionFetcher/GTMSessionFetcher.h>
#import <OCMock/OCMock.h>
#endif

// Create a BLOCK to store the actual address for arg in param.
#define SAVE_TO_ARG_BLOCK(param) [OCMArg checkWithBlock:^(id arg) {\
    param = arg;\
    return YES;\
}]

#define COPY_TO_ARG_BLOCK(param) [OCMArg checkWithBlock:^(id arg) {\
    param = [arg copy];\
    return YES;\
}]

/// `NSUserDefaults` suite name for testing with `GIDAppCheck`.
static NSString *const kUserDefaultsSuiteName = @"GIDAppCheckKeySuiteName";

static NSString * const kFakeGaiaID = @"123456789";
static NSString * const kFakeIDToken = @"FakeIDToken";
static NSString * const kClientId = @"FakeClientID";
static NSString * const kDotReversedClientId = @"FakeClientID";
static NSString * const kClientId2 = @"FakeClientID2";
static NSString * const kServerClientId = @"FakeServerClientID";
static NSString * const kLanguage = @"FakeLanguage";
static NSString * const kScope = @"FakeScope";
static NSString * const kScope2 = @"FakeScope2";
static NSString * const kAuthCode = @"FakeAuthCode";
static NSString * const kKeychainName = @"auth";
static NSString * const kUserEmail = @"FakeUserEmail";
static NSString * const kVerifier = @"FakeVerifier";
static NSString * const kOpenIDRealm = @"FakeRealm";
static NSString * const kFakeHostedDomain = @"fakehosteddomain.com";
static NSString * const kFakeUserName = @"fake username";
static NSString * const kFakeUserGivenName = @"fake";
static NSString * const kFakeUserFamilyName = @"username";
static NSString * const kFakeUserPictureURL = @"fake_user_picture_url";

static NSString * const kContinueURL = @"com.google.UnitTests:/oauth2callback";
static NSString * const kContinueURLWithClientID = @"FakeClientID:/oauth2callback";
static NSString * const kWrongSchemeURL = @"wrong.app:/oauth2callback";
static NSString * const kWrongPathURL = @"com.google.UnitTests:/wrong_path";

static NSString * const kEMMRestartAuthURL =
     @"com.google.UnitTests:///emmcallback?action=restart_auth";
static NSString * const kEMMWrongPathURL =
     @"com.google.UnitTests:///unknowcallback?action=restart_auth";
static NSString * const kEMMWrongActionURL =
     @"com.google.UnitTests:///emmcallback?action=unrecognized";
static NSString * const kDevicePolicyAppBundleID = @"com.google.DevicePolicy";

static NSString * const kFingerprintKeychainName = @"fingerprint";
static NSString * const kVerifierKeychainName = @"verifier";
static NSString * const kVerifierKey = @"verifier";
static NSString * const kOpenIDRealmKey = @"openid.realm";
static NSString * const kSavedKeychainServiceName = @"saved-keychain";
static NSString * const kKeychainAccountName = @"GooglePlus";
static NSString * const kUserNameKey = @"name";
static NSString * const kUserGivenNameKey = @"givenName";
static NSString * const kUserFamilyNameKey = @"familyName";
static NSString * const kUserImageKey = @"picture";
static NSString * const kAppName = @"UnitTests";
static NSString * const kUserIDKey = @"userID";
static NSString * const kHostedDomainKey = @"hostedDomain";
static NSString * const kIDTokenExpirationKey = @"idTokenExp";
static NSString * const kScopeKey = @"scope";

// Basic profile (Fat ID Token / userinfo endpoint) keys
static NSString *const kBasicProfilePictureKey = @"picture";
static NSString *const kBasicProfileNameKey = @"name";
static NSString *const kBasicProfileGivenNameKey = @"given_name";
static NSString *const kBasicProfileFamilyNameKey = @"family_name";

static NSString * const kCustomKeychainName = @"CUSTOM_KEYCHAIN_NAME";
static NSString * const kAddActivity = @"http://schemas.google.com/AddActivity";
static NSString * const kErrorDomain = @"ERROR_DOMAIN";
static NSInteger const kErrorCode = 212;

static NSString *const kDriveScope = @"https://www.googleapis.com/auth/drive";

static NSString *const kTokenURL = @"https://oauth2.googleapis.com/token";

static NSString *const kFakeURL = @"http://foo.com";

static NSString *const kEMMSupport = @"1";

static NSString *const kGrantedScope = @"grantedScope";
static NSString *const kNewScope = @"newScope";

static NSString *const kEssentialAuthTimeClaimJsonString =
    @"{\"id_token\":{\"auth_time\":{\"essential\":true}}}";
static NSString *const kNonEssentialAuthTimeClaimJsonString =
    @"{\"id_token\":{\"auth_time\":{\"essential\":false}}}";

static NSString *const kEssentialAMRClaimJsonString =
    @"{\"id_token\":{\"amr\":{\"essential\":true}}}";
static NSString *const kNonEssentialAMRClaimJsonString =
    @"{\"id_token\":{\"amr\":{\"essential\":false}}}";

static NSString *const kMultipleClaimsJsonString =
    @"{\"id_token\":{\"amr\":{\"essential\":false},\"auth_time\":{\"essential\":false}}}";

// This class extension exposes GIDSignIn methods to our tests.
@interface GIDSignIn ()

// Exposing private method so we can call it to disambiguate between interactive and non-interactive
// sign-in attempts for the purposes of testing the GIDSignInUIDelegate (which should not be
// called in the case of a non-interactive sign in).
- (void)authenticateMaybeInteractively:(BOOL)interactive withParams:(NSDictionary *)params;

- (BOOL)assertValidPresentingViewContoller;

@end

@interface GIDSignInTest : XCTestCase {
@private
  OIDFakeAuthorizationService *_authorizationService;   // stands in for AppAuth
  GTMAuthSessionStoreFake *_authSessionStore;           // stands in for the keychain
  GIDFakeFetcherService *_fetcherService;               // records the SDK's own HTTPS requests
  GIDFakeAuthStateMigration *_authStateMigrationService;  // records migration invocations
  GIDFakeMainBundle *_fakeMainBundle;                   // supplies Info.plist config and schemes
  NSUserDefaults *_testUserDefaults;                    // isolated user defaults suite
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
  UIViewController *_presentingViewController;          // presentation target on iOS
#elif TARGET_OS_OSX
  NSWindow *_presentingWindow;                          // presentation target on macOS
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
  GIDSignIn *_signIn;                                   // the instance under test
  NSString *_hint;                                      // login hint passed to sign-in helpers
  GIDSignInCompletion _completion;   // the shared completion that records into the two below
  BOOL _completionCalled;            // whether _completion has been invoked
  GIDSignInResult *_signInResult;    // result passed to _completion
  NSError *_authError;               // error passed to _completion
#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST
  BOOL _isEligibleForEMM;            // whether the current iOS version supports EMM
#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST
}
@end

@implementation GIDSignInTest

#pragma mark - Lifecycle

- (void)setUp {
  [super setUp];
#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST
  _isEligibleForEMM = [UIDevice currentDevice].systemVersion.integerValue >= 9;
#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST

#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
  _presentingViewController = [[UIViewController alloc] init];
#elif TARGET_OS_OSX
  _presentingWindow = [[NSWindow alloc] init];
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST

  _authorizationService = [[OIDFakeAuthorizationService alloc] init];
  _authSessionStore = [[GTMAuthSessionStoreFake alloc] init];
  _fetcherService = [[GIDFakeFetcherService alloc] init];
  _authStateMigrationService = [[GIDFakeAuthStateMigration alloc] init];
  _fakeMainBundle = [[GIDFakeMainBundle alloc] initWithClientID:kClientId];
  [_fakeMainBundle fakeAllSchemesSupported];

  _testUserDefaults = [[NSUserDefaults alloc] initWithSuiteName:kUserDefaultsSuiteName];
  [_testUserDefaults removePersistentDomainForName:kUserDefaultsSuiteName];
  [_testUserDefaults setBool:YES forKey:kAppHasRunBeforeKey];

  _hint = nil;
  [self resetSignIn];
}

- (void)tearDown {
  [_testUserDefaults removePersistentDomainForName:kUserDefaultsSuiteName];
  [GIDSignInPreferences resetWrapperIdentifier];
  [super tearDown];
}

#pragma mark - Tests

#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST
- (void)testConfigureSucceeds {
  if (@available(iOS 14, *)) {
    XCTestExpectation *configureSucceedsExpecation =
        [self expectationWithDescription:@"Configure succeeds expectation"];

    GACAppCheckToken *token = [[GACAppCheckToken alloc] initWithToken:@"foo"
                                                       expirationDate:[NSDate distantFuture]];
    GIDAppCheckProviderFake *fakeProvider =
        [[GIDAppCheckProviderFake alloc] initWithAppCheckToken:token error:nil];
    GIDAppCheck *appCheck = [[GIDAppCheck alloc] initWithAppCheckProvider:fakeProvider
                                                             userDefaults:_testUserDefaults];

    GIDSignIn *signIn = [[GIDSignIn alloc] initWithKeychainStore:_authSessionStore
                                       authStateMigrationService:_authStateMigrationService
                                                        appCheck:appCheck
                                                          bundle:_fakeMainBundle
                                                    userDefaults:_testUserDefaults
                                            authorizationService:_authorizationService
                                                  fetcherService:_fetcherService];
    [signIn configureWithCompletion:^(NSError *_Nullable error) {
      XCTAssertNil(error);
      [configureSucceedsExpecation fulfill];
    }];

    [self waitForExpectations:@[ configureSucceedsExpecation ] timeout:1];
    XCTAssertTrue(appCheck.isPrepared);
  }
}

- (void)testConfigureFailsWithProviderError {
  if (@available(iOS 14, *)) {
    XCTestExpectation *configureFailsExpecation =
        [self expectationWithDescription:@"Configure fails expectation"];

    NSError *expectedError = [NSError errorWithDomain:kGIDAppCheckErrorDomain
                                                 code:kGIDAppCheckProviderFakeError
                                             userInfo:nil];
    GIDAppCheckProviderFake *fakeProvider =
        [[GIDAppCheckProviderFake alloc] initWithAppCheckToken:nil error:expectedError];
    GIDAppCheck *appCheck = [[GIDAppCheck alloc] initWithAppCheckProvider:fakeProvider
                                                             userDefaults:_testUserDefaults];

    GIDSignIn *signIn = [[GIDSignIn alloc] initWithKeychainStore:_authSessionStore
                                       authStateMigrationService:_authStateMigrationService
                                                        appCheck:appCheck
                                                          bundle:_fakeMainBundle
                                                    userDefaults:_testUserDefaults
                                            authorizationService:_authorizationService
                                                  fetcherService:_fetcherService];

    // Should fail and stay unprepared when the provider returns an error
    [signIn configureWithCompletion:^(NSError *_Nullable error) {
      XCTAssertNotNil(error);
      XCTAssertEqualObjects(error, expectedError);
      [configureFailsExpecation fulfill];
    }];

    [self waitForExpectations:@[ configureFailsExpecation ] timeout:1];
    XCTAssertFalse(appCheck.isPrepared);
  }
}
#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST

- (void)testInitWithKeychainStore {
  GIDSignIn *signIn = [[GIDSignIn alloc] initWithKeychainStore:_authSessionStore
                                     authStateMigrationService:_authStateMigrationService
                                                        bundle:_fakeMainBundle
                                                  userDefaults:_testUserDefaults
                                          authorizationService:_authorizationService
                                                fetcherService:_fetcherService];
  XCTAssertNotNil(signIn.configuration);
  XCTAssertEqualObjects(signIn.configuration.clientID, kClientId);
  XCTAssertNil(signIn.configuration.serverClientID);
  XCTAssertNil(signIn.configuration.hostedDomain);
  XCTAssertNil(signIn.configuration.openIDRealm);
}

- (void)testInitWithKeychainStore_noConfig {
  [_fakeMainBundle fakeWithClientID:nil
                     serverClientID:nil
                       hostedDomain:nil
                        openIDRealm:nil];
  GIDSignIn *signIn = [[GIDSignIn alloc] initWithKeychainStore:_authSessionStore
                                     authStateMigrationService:_authStateMigrationService
                                                        bundle:_fakeMainBundle
                                                  userDefaults:_testUserDefaults
                                          authorizationService:_authorizationService
                                                fetcherService:_fetcherService];
  XCTAssertNil(signIn.configuration);
}

- (void)testInitWithKeychainStore_fullConfig {
  [_fakeMainBundle fakeWithClientID:kClientId
                     serverClientID:kServerClientId
                       hostedDomain:kFakeHostedDomain
                        openIDRealm:kOpenIDRealm];

  GIDSignIn *signIn = [[GIDSignIn alloc] initWithKeychainStore:_authSessionStore
                                     authStateMigrationService:_authStateMigrationService
                                                        bundle:_fakeMainBundle
                                                  userDefaults:_testUserDefaults
                                          authorizationService:_authorizationService
                                                fetcherService:_fetcherService];
  XCTAssertNotNil(signIn.configuration);
  XCTAssertEqualObjects(signIn.configuration.clientID, kClientId);
  XCTAssertEqualObjects(signIn.configuration.serverClientID, kServerClientId);
  XCTAssertEqualObjects(signIn.configuration.hostedDomain, kFakeHostedDomain);
  XCTAssertEqualObjects(signIn.configuration.openIDRealm, kOpenIDRealm);
}

- (void)testInitWithKeychainStore_invalidConfig {
  [_fakeMainBundle fakeWithClientID:@[ @"bad", @"config", @"values" ]
                     serverClientID:nil
                       hostedDomain:nil
                        openIDRealm:nil];
  GIDSignIn *signIn = [[GIDSignIn alloc] initWithKeychainStore:_authSessionStore
                                     authStateMigrationService:_authStateMigrationService
                                                        bundle:_fakeMainBundle
                                                  userDefaults:_testUserDefaults
                                          authorizationService:_authorizationService
                                                fetcherService:_fetcherService];
  XCTAssertNil(signIn.configuration);
}

- (void)testInitWithKeychainStore_attemptsMigration {
  XCTestExpectation *expectation = [self expectationWithDescription:@"Callback should be called."];
  _authStateMigrationService.migrationInvokedCallback =
      ^(NSURL *tokenURL, NSString *callbackPath, BOOL isFreshInstall) {
        XCTAssertFalse(isFreshInstall);
        [expectation fulfill];
      };

  GIDSignIn *signIn = [[GIDSignIn alloc] initWithKeychainStore:_authSessionStore
                                     authStateMigrationService:_authStateMigrationService
                                                        bundle:_fakeMainBundle
                                                  userDefaults:_testUserDefaults
                                          authorizationService:_authorizationService
                                                fetcherService:_fetcherService];

  XCTAssertNotNil(signIn.configuration);
  [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testRestorePreviousSignInNoRefresh_hasPreviousUser {
  [self storeSessionWithAuthState:[self authStateWithIDToken:[OIDTokenResponse fatIDToken]
                                                 accessToken:kAccessToken
                                                   expiresIn:nil]];

  XCTAssertTrue([_signIn restorePreviousSignInNoRefresh]);
  XCTAssertEqualObjects(_signIn.currentUser.userID, kUserID);
  XCTAssertEqualObjects(_signIn.currentUser.profile.name, kFatName);
  XCTAssertEqualObjects(_signIn.currentUser.profile.email, kFatEmail);
  XCTAssertEqualObjects(_signIn.currentUser.accessToken.tokenString, kAccessToken);
}

- (void)testRestoredPreviousSignInNoRefresh_hasNoPreviousUser {
  XCTAssertFalse([_signIn restorePreviousSignInNoRefresh]);
  XCTAssertNil(_signIn.currentUser);
}

- (void)testHasPreviousSignIn_HasBeenAuthenticated {
  [self storeSessionWithAuthState:[self authStateWithIDToken:nil
                                                 accessToken:kAccessToken
                                                   expiresIn:nil]];
  XCTAssertTrue([_signIn hasPreviousSignIn], @"should return |YES|");
  XCTAssertNotNil(_authSessionStore.savedAuthSession, @"should not remove keychain");
  XCTAssertFalse(_completionCalled, @"should not call delegate");
  XCTAssertNil(_authError, @"should have no error");
}

- (void)testHasPreviousSignIn_HasNotBeenAuthenticated {
  OIDAuthState *unauthorizedState =
      [[OIDAuthState alloc] initWithAuthorizationResponse:[OIDAuthorizationResponse testInstance]];
  [self storeSessionWithAuthState:unauthorizedState];
  XCTAssertFalse([_signIn hasPreviousSignIn], @"should return |NO|");
  XCTAssertNotNil(_authSessionStore.savedAuthSession, @"should not remove keychain");
  XCTAssertFalse(_completionCalled, @"should not call delegate");
}

- (void)testRestorePreviousSignInWhenSignedOut {
  OIDAuthState *unauthorizedState =
      [[OIDAuthState alloc] initWithAuthorizationResponse:[OIDAuthorizationResponse testInstance]];
  [self storeSessionWithAuthState:unauthorizedState];

  XCTestExpectation *expectation = [self expectationWithDescription:@"Callback should be called."];

  [_signIn restorePreviousSignInWithCompletion:^(GIDGoogleUser *_Nullable user,
                                                 NSError *_Nullable error) {
    [expectation fulfill];
    XCTAssertNil(user);
    XCTAssertNotNil(error, @"error should not have been nil");
    XCTAssertEqualObjects(error.domain,
                          kGIDSignInErrorDomain,
                          @"error domain should have been the sign-in error domain.");
    XCTAssertEqual(error.code,
                   kGIDSignInErrorCodeHasNoAuthInKeychain,
                   @"error code should have been the 'NoAuthInKeychain' error code.");
  }];

  [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testNotRestorePreviousSignInWhenSignedOutAndCompletionIsNil {
  OIDAuthState *unauthorizedState =
      [[OIDAuthState alloc] initWithAuthorizationResponse:[OIDAuthorizationResponse testInstance]];
  [self storeSessionWithAuthState:unauthorizedState];

  [_signIn restorePreviousSignInWithCompletion:nil];

  XCTAssertNil(_signIn.currentUser);
}

- (void)testRestorePreviousSignInWhenCompletionIsNil {
  [self storeSessionWithAuthState:[self authStateWithIDToken:nil
                                                 accessToken:kAccessToken
                                                   expiresIn:@(3600)]];
  XCTAssertNil(_signIn.currentUser);

  [_signIn restorePreviousSignInWithCompletion:nil];

  XCTestExpectation *expectation = [self expectationWithDescription:@"Main queue drained"];
  dispatch_async(dispatch_get_main_queue(), ^{
    [expectation fulfill];
  });
  [self waitForExpectations:@[ expectation ] timeout:1];

  XCTAssertNotNil(_signIn.currentUser);
  XCTAssertEqual(_authorizationService.tokenRequestCount, 0u);
}

- (void)testOAuthLogin {
  GIDGoogleUser *user = [self signInSuccessfully];
  XCTAssertEqualObjects(_signInResult.serverAuthCode, kServerAuthCode);
  XCTAssertEqualObjects(user.profile.name, kFatName);
  XCTAssertEqualObjects(user.profile.givenName, kFatGivenName);
  XCTAssertEqualObjects(user.profile.familyName, kFatFamilyName);
  XCTAssertTrue(user.profile.hasImage);
  GTMAuthSession *savedSession = _authSessionStore.savedAuthSession;
  XCTAssertNotNil(savedSession);
  XCTAssertEqualObjects(savedSession.authState.lastTokenResponse.accessToken, kAccessToken);

  NSUInteger tokenRequestCountBefore = _authorizationService.tokenRequestCount;
  XCTestExpectation *restoreExpectation =
      [self expectationWithDescription:@"Callback should be called"];
  __block GIDGoogleUser *restoredUser;
  [_signIn restorePreviousSignInWithCompletion:^(GIDGoogleUser *_Nullable callbackUser,
                                                 NSError *_Nullable error) {
    restoredUser = callbackUser;
    XCTAssertNil(error, @"should have no error");
    [restoreExpectation fulfill];
  }];
  [self waitForExpectations:@[ restoreExpectation ] timeout:1];

  XCTAssertEqual(restoredUser, user);
  XCTAssertEqual(_authorizationService.tokenRequestCount, tokenRequestCountBefore);
  XCTAssertEqual(_authSessionStore.savedAuthSession, savedSession);
}

- (void)testOAuthLogin_RestoredSignIn {
  [self storeSessionWithAuthState:[self authStateWithIDToken:nil
                                                 accessToken:kAccessToken
                                                   expiresIn:@(3600)]];

  XCTestExpectation *expectation = [self expectationWithDescription:@"Restored sign-in completes"];
  __block GIDGoogleUser *restoredUser;
  __block NSError *restoredError;
  [_signIn restorePreviousSignInWithCompletion:^(GIDGoogleUser *_Nullable user,
                                                 NSError *_Nullable error) {
    restoredUser = user;
    restoredError = error;
    [expectation fulfill];
  }];

  [self waitForExpectations:@[ expectation ] timeout:1];
  XCTAssertNil(restoredError);
  XCTAssertNotNil(_signIn.currentUser);
  XCTAssertEqual(_signIn.currentUser, restoredUser);
  XCTAssertEqual(_authorizationService.tokenRequestCount, 0u);
}

- (void)testOAuthLogin_RestoredSignInOldAccessToken {
  [self storeSessionWithAuthState:[self authStateWithIDToken:nil
                                                 accessToken:kAccessToken
                                                   expiresIn:@(300)]];

  XCTestExpectation *expectation = [self expectationWithDescription:@"Restored sign-in completes"];
  __block GIDGoogleUser *restoredUser;
  __block NSError *restoredError;
  [_signIn restorePreviousSignInWithCompletion:^(GIDGoogleUser *_Nullable user,
                                                 NSError *_Nullable error) {
    restoredUser = user;
    restoredError = error;
    [expectation fulfill];
  }];

  XCTAssertNotNil(_authorizationService.lastTokenRequest);
  XCTAssertEqualObjects(_authorizationService.lastTokenRequest.grantType,
                        OIDGrantTypeRefreshToken);
  XCTAssertEqualObjects(_authorizationService.lastTokenRequest.refreshToken, kRefreshToken);

  [self finishTokenRequestWithIDToken:nil accessToken:kAccessToken expiresIn:@(3600)];
  [self waitForExpectations:@[ expectation ] timeout:1];

  XCTAssertNil(restoredError);
  XCTAssertNotNil(_signIn.currentUser);
  XCTAssertEqual(_signIn.currentUser, restoredUser);
  XCTAssertNotNil(_authSessionStore.savedAuthSession);
}

- (void)testOAuthLogin_AdditionalScopes {
  [self startSignInWithHint:_hint additionalScopes:nil nonce:nil claims:nil];
  NSString *expectedScopeString = [@[ @"email", @"profile" ] componentsJoinedByString:@" "];
  XCTAssertEqualObjects(_authorizationService.lastAuthorizationRequest.scope, expectedScopeString);
  [self finishAuthorizationWithAdditionalParameters:nil nonce:nil errorString:nil];
  [self finishTokenRequestWithIDToken:nil accessToken:kAccessToken expiresIn:nil];
  [self waitForCompletion];

  [self resetSignIn];
  [self startSignInWithHint:_hint additionalScopes:@[ kScope ] nonce:nil claims:nil];
  expectedScopeString = [@[ kScope, @"email", @"profile" ] componentsJoinedByString:@" "];
  XCTAssertEqualObjects(_authorizationService.lastAuthorizationRequest.scope, expectedScopeString);
  [self finishAuthorizationWithAdditionalParameters:nil nonce:nil errorString:nil];
  [self finishTokenRequestWithIDToken:nil accessToken:kAccessToken expiresIn:nil];
  [self waitForCompletion];

  [self resetSignIn];
  [self startSignInWithHint:_hint additionalScopes:@[ kScope, kScope2 ] nonce:nil claims:nil];
  expectedScopeString = [@[ kScope, kScope2, @"email", @"profile" ] componentsJoinedByString:@" "];
  XCTAssertEqualObjects(_authorizationService.lastAuthorizationRequest.scope, expectedScopeString);
  [self finishAuthorizationWithAdditionalParameters:nil nonce:nil errorString:nil];
  [self finishTokenRequestWithIDToken:nil accessToken:kAccessToken expiresIn:nil];
  [self waitForCompletion];
}

- (void)testOAuthLogin_WithAuthTimeClaim_FormatsParametersCorrectly {
  GIDClaim *authTimeClaim = [GIDClaim authTimeClaim];
  GIDClaim *essentialAuthTimeClaim = [GIDClaim essentialAuthTimeClaim];

  [self startSignInWithHint:_hint
           additionalScopes:nil
                      nonce:nil
                     claims:[NSSet setWithObject:essentialAuthTimeClaim]];
  NSDictionary<NSString *, NSObject *> *params =
      _authorizationService.lastAuthorizationRequest.additionalParameters;
  XCTAssertEqualObjects(params[@"claims"],
                        kEssentialAuthTimeClaimJsonString,
                        @"Claims JSON should be correctly formatted");

  [self resetSignIn];
  [self startSignInWithHint:_hint
           additionalScopes:nil
                      nonce:nil
                     claims:[NSSet setWithObject:authTimeClaim]];
  NSDictionary<NSString *, NSObject *> *authParams =
      _authorizationService.lastAuthorizationRequest.additionalParameters;
  XCTAssertEqualObjects(authParams[@"claims"],
                        kNonEssentialAuthTimeClaimJsonString,
                        @"Claims JSON should be correctly formatted");
}

- (void)testOAuthLogin_WithAMRClaim_FormatsParametersCorrectly {
  GIDClaim *AMRClaim = [GIDClaim AMRClaim];
  GIDClaim *essentialAMRClaim = [GIDClaim essentialAMRClaim];

  [self startSignInWithHint:_hint
           additionalScopes:nil
                      nonce:nil
                     claims:[NSSet setWithObject:essentialAMRClaim]];
  NSDictionary<NSString *, NSObject *> *params =
      _authorizationService.lastAuthorizationRequest.additionalParameters;
  XCTAssertEqualObjects(params[@"claims"],
                        kEssentialAMRClaimJsonString,
                        @"Claims JSON should be correctly formatted");

  [self resetSignIn];
  [self startSignInWithHint:_hint
           additionalScopes:nil
                      nonce:nil
                     claims:[NSSet setWithObject:AMRClaim]];
  NSDictionary<NSString *, NSObject *> *authParams =
      _authorizationService.lastAuthorizationRequest.additionalParameters;
  XCTAssertEqualObjects(authParams[@"claims"],
                        kNonEssentialAMRClaimJsonString,
                        @"Claims JSON should be correctly formatted");
}

- (void)testOAuthLogin_WithMultipleClaims_FormatsParametersCorrectly {
  GIDClaim *authTimeClaim = [GIDClaim authTimeClaim];
  GIDClaim *AMRClaim = [GIDClaim AMRClaim];
  NSSet<GIDClaim *> *claims = [NSSet setWithArray:@[ authTimeClaim, AMRClaim ]];

  [self startSignInWithHint:_hint additionalScopes:nil nonce:nil claims:claims];
  NSDictionary<NSString *, NSObject *> *params =
      _authorizationService.lastAuthorizationRequest.additionalParameters;
  XCTAssertEqualObjects(params[@"claims"],
                        kMultipleClaimsJsonString,
                        @"Claims JSON should be correctly formatted");
}

- (void)testOAuthLogin_WithMultipleClaims_ReturnsIdTokenWithCorrectClaims {
  GIDClaim *authTimeClaim = [GIDClaim authTimeClaim];
  GIDClaim *AMRClaim = [GIDClaim AMRClaim];
  NSSet<GIDClaim *> *claims = [NSSet setWithArray:@[ authTimeClaim, AMRClaim ]];

  [self startSignInWithHint:_hint additionalScopes:nil nonce:nil claims:claims];
  [self finishAuthorizationWithAdditionalParameters:nil nonce:nil errorString:nil];
  [self finishTokenRequestWithIDToken:[OIDTokenResponse fatIDTokenWithClaims]
                          accessToken:kAccessToken
                            expiresIn:nil];
  [self waitForCompletion];

  XCTAssertNotNil(_signIn.currentUser,
                  @"The currentUser should not be nil after a successful sign-in.");
  NSString *idTokenString = _signIn.currentUser.idToken.tokenString;
  XCTAssertNotNil(idTokenString, @"ID token string should not be nil.");
  NSArray<NSString *> *components = [idTokenString componentsSeparatedByString:@"."];
  XCTAssertEqual(components.count, 3u, @"JWT should have 3 parts.");
  NSData *payloadData = [[NSData alloc]
      initWithBase64EncodedString:components[1]
                          options:NSDataBase64DecodingIgnoreUnknownCharacters];
  NSDictionary<NSString *, id> *receivedClaims =
      [NSJSONSerialization JSONObjectWithData:payloadData
                                      options:0
                                        error:nil];
  XCTAssertEqualObjects(receivedClaims[@"auth_time"],
                        kAuthTime,
                        @"The 'auth_time' claim should be present and correct.");
  XCTAssertEqualObjects(receivedClaims[@"amr"],
                        [OIDTokenResponse stubbedAMRValues],
                        @"The 'amr' claim should be present and correct.");
}

- (void)testAddScopes {
  GIDGoogleUser *originalUser = [self signInSuccessfully];
  GTMAuthSession *initialSession = _authSessionStore.savedAuthSession;
  XCTAssertNotNil(initialSession);

  XCTestExpectation *addScopesExpectation =
      [self expectationWithDescription:@"addScopes completion called"];
  __block GIDSignInResult *addScopesResult;
  __block NSError *addScopesError;
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
  [_signIn addScopes:@[ kNewScope ]
      presentingViewController:_presentingViewController
#elif TARGET_OS_OSX
  [_signIn addScopes:@[ kNewScope ]
              presentingWindow:_presentingWindow
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
                    completion:^(GIDSignInResult *_Nullable signInResult,
                                 NSError *_Nullable error) {
    addScopesResult = signInResult;
    addScopesError = error;
    [addScopesExpectation fulfill];
  }];

  OIDAuthorizationRequest *authRequest = _authorizationService.lastAuthorizationRequest;
  XCTAssertNotNil(authRequest);
  XCTAssertEqualObjects(authRequest.additionalParameters[@"login_hint"], kFatEmail);
  NSSet<NSString *> *requestedScopes =
      [NSSet setWithArray:[authRequest.scope componentsSeparatedByString:@" "]];
  NSSet<NSString *> *expectedScopes =
      [NSSet setWithObjects:kNewScope, OIDAuthorizationRequestTestingScope2, nil];
  XCTAssertEqualObjects(requestedScopes, expectedScopes);

  [self finishAuthorizationWithAdditionalParameters:nil nonce:nil errorString:nil];
  [self finishTokenRequestWithIDToken:nil accessToken:kAccessToken expiresIn:nil];
  [self waitForExpectations:@[ addScopesExpectation ] timeout:1];

  XCTAssertNil(addScopesError);
  XCTAssertNotNil(addScopesResult);
  XCTAssertEqual(addScopesResult.user, originalUser);
  XCTAssertNotNil(_authSessionStore.savedAuthSession);
  XCTAssertNotEqual(_authSessionStore.savedAuthSession, initialSession);
}

- (void)testAddScopes_WithPreviouslyRequestedClaims {
  GIDClaim *authTimeClaim = [GIDClaim authTimeClaim];
  [self startSignInWithHint:_hint
           additionalScopes:nil
                      nonce:nil
                     claims:[NSSet setWithObject:authTimeClaim]];
  [self finishAuthorizationWithAdditionalParameters:nil nonce:nil errorString:nil];
  [self finishTokenRequestWithIDToken:nil accessToken:kAccessToken expiresIn:nil];
  [self waitForCompletion];
  GIDGoogleUser *originalUser = _signIn.currentUser;
  XCTAssertNotNil(originalUser);
  GTMAuthSession *initialSession = _authSessionStore.savedAuthSession;

  XCTestExpectation *addScopesExpectation =
      [self expectationWithDescription:@"addScopes completion called"];
  __block GIDSignInResult *addScopesResult;
  __block NSError *addScopesError;
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
  [_signIn addScopes:@[ kNewScope ]
      presentingViewController:_presentingViewController
#elif TARGET_OS_OSX
  [_signIn addScopes:@[ kNewScope ]
              presentingWindow:_presentingWindow
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
                    completion:^(GIDSignInResult *_Nullable signInResult,
                                 NSError *_Nullable error) {
    addScopesResult = signInResult;
    addScopesError = error;
    [addScopesExpectation fulfill];
  }];

  OIDAuthorizationRequest *authRequest = _authorizationService.lastAuthorizationRequest;
  XCTAssertNotNil(authRequest);
  XCTAssertEqualObjects(authRequest.additionalParameters[@"login_hint"], kFatEmail);
  NSSet<NSString *> *requestedScopes =
      [NSSet setWithArray:[authRequest.scope componentsSeparatedByString:@" "]];
  NSSet<NSString *> *expectedScopes =
      [NSSet setWithObjects:kNewScope, OIDAuthorizationRequestTestingScope2, nil];
  XCTAssertEqualObjects(requestedScopes, expectedScopes);
  XCTAssertEqualObjects(authRequest.additionalParameters[@"claims"],
                        kNonEssentialAuthTimeClaimJsonString,
                        @"Claims JSON should be correctly formatted");

  [self finishAuthorizationWithAdditionalParameters:nil nonce:nil errorString:nil];
  [self finishTokenRequestWithIDToken:nil accessToken:kAccessToken expiresIn:nil];
  [self waitForExpectations:@[ addScopesExpectation ] timeout:1];

  XCTAssertNil(addScopesError);
  XCTAssertEqual(addScopesResult.user, originalUser);
  XCTAssertNotNil(_authSessionStore.savedAuthSession);
  XCTAssertNotEqual(_authSessionStore.savedAuthSession, initialSession);
}

#pragma mark - Helpers

// Recreates `_signIn` and resets the shared completion recording state.
- (void)resetSignIn {
  _completionCalled = NO;
  _signInResult = nil;
  _authError = nil;

  _signIn = [[GIDSignIn alloc] initWithKeychainStore:_authSessionStore
                           authStateMigrationService:_authStateMigrationService
                                              bundle:_fakeMainBundle
                                        userDefaults:_testUserDefaults
                                authorizationService:_authorizationService
                                      fetcherService:_fetcherService];

  __weak GIDSignInTest *weakSelf = self;
  _completion = ^(GIDSignInResult *_Nullable signInResult, NSError *_Nullable error) {
    GIDSignInTest *strongSelf = weakSelf;
    if (!strongSelf) {
      return;
    }
    if (!signInResult) {
      XCTAssertNotNil(error, @"should have an error if the signInResult is nil");
    }
    XCTAssertFalse(strongSelf->_completionCalled, @"callback already called");
    strongSelf->_completionCalled = YES;
    strongSelf->_signInResult = signInResult;
    strongSelf->_authError = error;
  };
}

// Returns a fat ID token with an expiration date in the future.
- (NSString *)freshFatIDToken {
  NSTimeInterval exp = [[NSDate date] timeIntervalSince1970] + kAccessTokenExpiresIn;
  return [OIDTokenResponse idTokenWithSub:kUserID exp:@(exp) fat:YES];
}

// Returns an OIDAuthState holding a token response built from the arguments (fat ID token by
// default).
- (OIDAuthState *)authStateWithIDToken:(nullable NSString *)idToken
                           accessToken:(NSString *)accessToken
                             expiresIn:(nullable NSNumber *)expiresIn {
  OIDTokenResponse *tokenResponse =
      [OIDTokenResponse testInstanceWithIDToken:idToken ?: [self freshFatIDToken]
                                    accessToken:accessToken
                                      expiresIn:expiresIn
                                   refreshToken:kRefreshToken
                                   tokenRequest:nil];
  return [OIDAuthState testInstanceWithTokenResponse:tokenResponse];
}

// Stores a GTMAuthSession for `authState` in the fake store, as a previous sign-in would have.
- (GTMAuthSession *)storeSessionWithAuthState:(OIDAuthState *)authState {
  GTMAuthSession *session = [[GTMAuthSession alloc] initWithAuthState:authState];
  _authSessionStore.savedAuthSession = session;
  return session;
}

// Starts an interactive sign-in with the given options and asserts that the fake service
// received the request.
- (void)startSignInWithHint:(nullable NSString *)hint
           additionalScopes:(nullable NSArray<NSString *> *)additionalScopes
                      nonce:(nullable NSString *)nonce
                     claims:(nullable NSSet<GIDClaim *> *)claims {
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
  [_signIn signInWithPresentingViewController:_presentingViewController
                                         hint:hint
                             additionalScopes:additionalScopes
                                        nonce:nonce
                                       claims:claims
                                   completion:_completion];
#elif TARGET_OS_OSX
  [_signIn signInWithPresentingWindow:_presentingWindow
                                 hint:hint
                     additionalScopes:additionalScopes
                                nonce:nonce
                               claims:claims
                           completion:_completion];
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST

  XCTAssertNotNil(_authorizationService.lastAuthorizationRequest);
  XCTAssertNotNil(_authorizationService.lastAuthorizationCallback);
#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST
  XCTAssertTrue([_authorizationService.lastAuthorizationExternalUserAgent
      isKindOfClass:[OIDExternalUserAgentIOS class]]);
  XCTAssertEqual(
      ((OIDExternalUserAgentIOS *)_authorizationService.lastAuthorizationExternalUserAgent)
          .presentingViewController,
      _presentingViewController);
#elif TARGET_OS_OSX
  XCTAssertTrue([_authorizationService.lastAuthorizationExternalUserAgent
      isKindOfClass:[OIDExternalUserAgentMac class]]);
  XCTAssertEqual(
      ((OIDExternalUserAgentMac *)_authorizationService.lastAuthorizationExternalUserAgent)
          .presentingWindow,
      _presentingWindow);
#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST

  NSDictionary<NSString *, NSObject *> *params =
      _authorizationService.lastAuthorizationRequest.additionalParameters;
  XCTAssertEqualObjects(params[@"include_granted_scopes"], @"true");
  XCTAssertEqualObjects(params[kSDKVersionLoggingParameter], [GIDSignInPreferences sdkVersion]);
  XCTAssertEqualObjects(params[kEnvironmentLoggingParameter], [GIDSignInPreferences environment]);
}

// Completes the pending authorization request with a response built from the arguments.
- (void)finishAuthorizationWithAdditionalParameters:
            (nullable NSDictionary<NSString *, NSString *> *)additionalParameters
                                              nonce:(nullable NSString *)nonce
                                        errorString:(nullable NSString *)errorString {
  OIDAuthorizationResponse *testResponse =
      [OIDAuthorizationResponse testInstanceWithAdditionalParameters:additionalParameters
                                                               nonce:nonce
                                                         errorString:errorString];
  NSMutableDictionary<NSString *, NSObject<NSCopying> *> *parameters =
      [NSMutableDictionary dictionary];
  if (testResponse.authorizationCode) {
    parameters[@"code"] = testResponse.authorizationCode;
  }
  if (testResponse.state) {
    parameters[@"state"] = testResponse.state;
  }
  if (testResponse.tokenType) {
    parameters[@"token_type"] = testResponse.tokenType;
  }
  if (testResponse.additionalParameters) {
    [parameters addEntriesFromDictionary:testResponse.additionalParameters];
  }
  OIDAuthorizationRequest *request =
      _authorizationService.lastAuthorizationRequest ?: testResponse.request;
  OIDAuthorizationResponse *response =
      [[OIDAuthorizationResponse alloc] initWithRequest:request parameters:parameters];
  _authorizationService.lastAuthorizationCallback(response, nil);
}

// Completes the pending token request with a response built from the arguments.
- (void)finishTokenRequestWithIDToken:(nullable NSString *)idToken
                          accessToken:(NSString *)accessToken
                            expiresIn:(nullable NSNumber *)expiresIn {
  XCTAssertNotNil(_authorizationService.lastTokenRequest);
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  OIDTokenResponse *response =
      [OIDTokenResponse testInstanceWithIDToken:idToken ?: [self freshFatIDToken]
                                    accessToken:accessToken
                                      expiresIn:expiresIn
                                   refreshToken:kRefreshToken
                                   tokenRequest:_authorizationService.lastTokenRequest];
  _authorizationService.lastTokenCallback(response, nil);
}

// Waits for the sign-in completion to be called on the main queue.
- (void)waitForCompletion {
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1];
  while (!_completionCalled && [deadline timeIntervalSinceNow] > 0) {
    [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                             beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
  }
  XCTAssertTrue(_completionCalled, @"the sign-in completion was not called within 1s");
}

// Runs the full happy path (start, authorize, exchange the code for the fat ID token, wait) and
// returns the signed-in user.
- (GIDGoogleUser *)signInSuccessfully {
  [self startSignInWithHint:_hint additionalScopes:nil nonce:nil claims:nil];
  [self finishAuthorizationWithAdditionalParameters:nil nonce:nil errorString:nil];
  [self finishTokenRequestWithIDToken:nil accessToken:kAccessToken expiresIn:nil];
  [self waitForCompletion];
  XCTAssertNil(_authError);
  XCTAssertNotNil(_signIn.currentUser);
  return _signIn.currentUser;
}

@end

// The GIDSignIn tests that still use OCMock. They move into GIDSignInTest a group at a time,
// and this class is removed once it is empty.
@interface GIDSignInOCMockTest : XCTestCase {
@private
  // Whether or not the OS version is eligible for EMM.
  BOOL _isEligibleForEMM;

  // Mock |OIDAuthState|.
  id _authState;

  // Mock |OIDTokenResponse|.
  id _tokenResponse;

  // Mock |OIDTokenRequest|.
  id _tokenRequest;

  // Mock |GTMAuthSession|.
  id _authorization;

  // Mock |GTMKeychainStore|.
  id _keychainStore;

#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
  // The presenting view controller passed to the sign-in calls.
  UIViewController *_presentingViewController;
#elif TARGET_OS_OSX
  // The presenting window passed to the sign-in calls.
  NSWindow *_presentingWindow;
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST

  // Mock for |GIDGoogleUser|.
  id _user;

  // Mock for |OIDAuthorizationService|
  id _oidAuthorizationService;

  // Parameter saved from delegate call.
  NSError *_authError;

  // Whether callback block has been called.
  BOOL _completionCalled;

  // Fake for |GIDAuthStateMigration|.
  GIDFakeAuthStateMigration *_authStateMigrationService;

  // Fake fetcher service to emulate network requests.
  GIDFakeFetcherService *_fetcherService;

  // The bundle injected into |GIDSignIn| in place of the host app's main bundle.
  GIDFakeMainBundle *_fakeMainBundle;

  // Whether |saveParamsToKeychainForName:authentication:| has been called.
  BOOL _keychainSaved;

  // Whether |removeAuthFromKeychainForName:| has been called.
  BOOL _keychainRemoved;

  // The |GIDSignIn| object being tested.
  GIDSignIn *_signIn;

  // The configuration to be used when testing |GIDSignIn|.
  GIDConfiguration *_configuration;

  // The login hint to be used when testing |GIDSignIn|.
  NSString *_hint;

  // The completion to be used when testing |GIDSignIn|.
  GIDSignInCompletion _completion;

  // The saved authorization request.
  OIDAuthorizationRequest *_savedAuthorizationRequest;

#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
  // The saved presentingViewController from the authorization request.
  UIViewController *_savedPresentingViewController;
#elif TARGET_OS_OSX
  // The saved presentingWindow from the authorization request.
  NSWindow *_savedPresentingWindow;
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST

  // The saved authorization callback.
  OIDAuthorizationCallback _savedAuthorizationCallback;

  // The saved token request.
  OIDTokenRequest *_savedTokenRequest;

  // The saved token request callback.
  OIDTokenCallback _savedTokenCallback;

  // Status returned by saveAuthorization:toKeychainForName:
  BOOL _saveAuthorizationReturnValue;

  // Test user defaults injected into |GIDSignIn| (and used by |GIDAppCheck|).
  NSUserDefaults *_testUserDefaults;
}
@end

@implementation GIDSignInOCMockTest

#pragma mark - Lifecycle

- (void)setUp {
  [super setUp];
#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST
  _isEligibleForEMM = [UIDevice currentDevice].systemVersion.integerValue >= 9;
#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST
  _saveAuthorizationReturnValue = YES;

  // States
  _completionCalled = NO;
  _keychainSaved = NO;
  _keychainRemoved = NO;

  // Mocks
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
  _presentingViewController = [[UIViewController alloc] init];
#elif TARGET_OS_OSX
  _presentingWindow = [[NSWindow alloc] init];
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
  _authState = OCMClassMock([OIDAuthState class]);
  OCMStub([_authState alloc]).andReturn(_authState);
  OCMStub([_authState initWithAuthorizationResponse:OCMOCK_ANY]).andReturn(_authState);
  _tokenResponse = OCMStrictClassMock([OIDTokenResponse class]);
  OCMStub([_tokenResponse additionalParameters]).andReturn(@{});
  _tokenRequest = OCMStrictClassMock([OIDTokenRequest class]);
  _authorization = OCMStrictClassMock([GTMAuthSession class]);
  _keychainStore = OCMStrictClassMock([GTMKeychainStore class]);
  OCMStub(
    [_keychainStore retrieveAuthSessionWithItemName:OCMOCK_ANY error:OCMArg.anyObjectRef]
  ).andReturn(_authorization);
  OCMStub([_keychainStore retrieveAuthSessionWithError:nil]).andReturn(_authorization);
  OCMStub([_authorization alloc]).andReturn(_authorization);
  OCMStub([_authorization initWithAuthState:OCMOCK_ANY]).andReturn(_authorization);
  OCMStub(
    [_keychainStore removeAuthSessionWithError:OCMArg.anyObjectRef]
  ).andDo(^(NSInvocation *invocation) {
    self->_keychainRemoved = YES;
  });
  _user = OCMStrictClassMock([GIDGoogleUser class]);
  _oidAuthorizationService = OCMStrictClassMock([OIDAuthorizationService class]);
  OCMStub([_oidAuthorizationService
      presentAuthorizationRequest:SAVE_TO_ARG_BLOCK(self->_savedAuthorizationRequest)
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
           presentingViewController:SAVE_TO_ARG_BLOCK(self->_savedPresentingViewController)
#elif TARGET_OS_OSX
           presentingWindow:SAVE_TO_ARG_BLOCK(self->_savedPresentingWindow)
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
                         callback:COPY_TO_ARG_BLOCK(self->_savedAuthorizationCallback)]);
  OCMStub([self->_oidAuthorizationService
      performTokenRequest:SAVE_TO_ARG_BLOCK(self->_savedTokenRequest)
      originalAuthorizationResponse:[OCMArg any]
      callback:COPY_TO_ARG_BLOCK(self->_savedTokenCallback)]);

  // Fakes
  _authStateMigrationService = [[GIDFakeAuthStateMigration alloc] init];
  _fetcherService = [[GIDFakeFetcherService alloc] init];
  _fakeMainBundle = [[GIDFakeMainBundle alloc] initWithClientID:kClientId];
  [_fakeMainBundle fakeAllSchemesSupported];

  // Object under test
  _testUserDefaults = [[NSUserDefaults alloc] initWithSuiteName:kUserDefaultsSuiteName];
  [_testUserDefaults setBool:YES forKey:kAppHasRunBeforeKey];

  _signIn = [[GIDSignIn alloc] initWithKeychainStore:_keychainStore
                           authStateMigrationService:_authStateMigrationService
                                              bundle:_fakeMainBundle
                                        userDefaults:_testUserDefaults
                                authorizationService:_oidAuthorizationService
                                      fetcherService:_fetcherService];
  _hint = nil;

  __weak GIDSignInOCMockTest *weakSelf = self;
  _completion = ^(GIDSignInResult *_Nullable signInResult, NSError * _Nullable error) {
    GIDSignInOCMockTest *strongSelf = weakSelf;
    if (!signInResult) {
      XCTAssertNotNil(error, @"should have an error if the signInResult is nil");
    }
    XCTAssertFalse(strongSelf->_completionCalled, @"callback already called");
    strongSelf->_completionCalled = YES;
    strongSelf->_authError = error;
  };
}

- (void)tearDown {
  OCMVerifyAll(_authState);
  OCMVerifyAll(_tokenResponse);
  OCMVerifyAll(_tokenRequest);
  OCMVerifyAll(_authorization);
  OCMVerifyAll(_user);
  OCMVerifyAll(_oidAuthorizationService);

  // The alloc stubs on these class mocks outlive the test. Stop them so they don't leak into
  // GIDSignInTest.
  [_authState stopMocking];
  [_authorization stopMocking];

  [_testUserDefaults removePersistentDomainForName:kUserDefaultsSuiteName];

  [GIDSignInPreferences resetWrapperIdentifier];
  [super tearDown];
}

#pragma mark - Tests

- (void)testOpenIDRealm {
  _signIn.configuration = [[GIDConfiguration alloc] initWithClientID:kClientId
                                                      serverClientID:nil
                                                        hostedDomain:nil
                                                         openIDRealm:kOpenIDRealm];

  OCMStub(
    [_keychainStore saveAuthSession:OCMOCK_ANY error:OCMArg.anyObjectRef]
  ).andDo(^(NSInvocation *invocation) {
    self->_keychainSaved = self->_saveAuthorizationReturnValue;
  });

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];

  NSDictionary<NSString *, NSString *> *params = _savedTokenRequest.additionalParameters;
  XCTAssertEqual(params[kOpenIDRealmKey], kOpenIDRealm, @"OpenID Realm should match.");
}

- (void)testManualNonce {
  _signIn.configuration = [[GIDConfiguration alloc] initWithClientID:kClientId
                                                      serverClientID:nil
                                                        hostedDomain:nil
                                                         openIDRealm:kOpenIDRealm];

  OCMStub(
    [_keychainStore saveAuthSession:OCMOCK_ANY error:OCMArg.anyObjectRef]
  ).andDo(^(NSInvocation *invocation) {
    self->_keychainSaved = self->_saveAuthorizationReturnValue;
  });

  NSString* manualNonce = @"manual_nonce";

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                        claimsError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO
                useAdditionalScopes:NO
                   additionalScopes:@[]
                        manualNonce:manualNonce
                             claims:nil];

  XCTAssertEqualObjects(_savedAuthorizationRequest.nonce,
                        manualNonce,
                        @"Provided nonce should match nonce in authorization request.");
}

- (void)testOAuthLogin_LoginHint {
  _hint = kUserEmail;

  OCMStub(
    [_keychainStore saveAuthSession:OCMOCK_ANY error:OCMArg.anyObjectRef]
  ).andDo(^(NSInvocation *invocation) {
    self->_keychainSaved = self->_saveAuthorizationReturnValue;
  });

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];

  NSDictionary<NSString *, NSObject *> *params = _savedAuthorizationRequest.additionalParameters;
  XCTAssertEqualObjects(params[@"login_hint"], kUserEmail, @"login hint should match");
}

- (void)testOAuthLogin_HostedDomain {
  _signIn.configuration = [[GIDConfiguration alloc] initWithClientID:kClientId
                                                      serverClientID:nil
                                                        hostedDomain:kHostedDomain
                                                         openIDRealm:nil];

  OCMStub(
    [_keychainStore saveAuthSession:OCMOCK_ANY error:OCMArg.anyObjectRef]
  ).andDo(^(NSInvocation *invocation) {
    self->_keychainSaved = self->_saveAuthorizationReturnValue;
  });

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];

  NSDictionary<NSString *, NSObject *> *params = _savedAuthorizationRequest.additionalParameters;
  XCTAssertEqualObjects(params[@"hd"], kHostedDomain, @"hosted domain should match");
}

- (void)testWrapperIdentifier_PresentInAuthorizationRequestWhenSet {
  GIDSignIn.wrapperIdentifier = @"firebase";
  OCMStub(
    [_keychainStore saveAuthSession:OCMOCK_ANY error:OCMArg.anyObjectRef]
  ).andDo(^(NSInvocation *invocation) {
    self->_keychainSaved = self->_saveAuthorizationReturnValue;
  });

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];

  NSDictionary<NSString *, NSObject *> *params = _savedAuthorizationRequest.additionalParameters;
  XCTAssertEqualObjects(params[@"gidwrapper"], @"firebase",
                        @"The authorization request should contain the 'gidwrapper' parameter "
                        "when set.");
}

- (void)testWrapperIdentifier_AbsentFromAuthorizationRequestWhenUnset {
  [GIDSignInPreferences resetWrapperIdentifier];
  OCMStub(
    [_keychainStore saveAuthSession:OCMOCK_ANY error:OCMArg.anyObjectRef]
  ).andDo(^(NSInvocation *invocation) {
    self->_keychainSaved = self->_saveAuthorizationReturnValue;
  });

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];

  NSDictionary<NSString *, NSObject *> *params = _savedAuthorizationRequest.additionalParameters;
  XCTAssertNil(params[@"gidwrapper"],
               @"The authorization request should not contain the 'gidwrapper' parameter "
               "when unset.");
}

- (void)testWrapperIdentifier_DroppedValueIsIgnored {
  XCTAssertNoThrow(GIDSignIn.wrapperIdentifier = @"firebasé",
                   @"Setting a dropped wrapper identifier should be ignored.");
  XCTAssertNil(GIDSignIn.wrapperIdentifier,
               @"The wrapper identifier should be nil after a dropped assignment.");
}

- (void)testWrapperIdentifier_PresentOnRevokeURL {
  GIDSignIn.wrapperIdentifier = @"my-sdk";

  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:kAccessToken] accessToken];

  [_signIn disconnectWithCompletion:nil];

  XCTAssertTrue([self isFetcherStarted], @"should start fetching");
  NSURL *url = [self fetchedURL];
  NSURLComponents *components = [NSURLComponents componentsWithURL:url
                                           resolvingAgainstBaseURL:NO];
  NSArray<NSURLQueryItem *> *queryItems = components.queryItems;

  XCTAssertEqualObjects([self valueForQueryItemName:@"gidwrapper" inArray:queryItems],
                        @"my-sdk", @"The revoke URL should contain the 'gidwrapper' parameter.");
  XCTAssertEqualObjects([self valueForQueryItemName:kSDKVersionLoggingParameter inArray:queryItems],
                        [GIDSignInPreferences sdkVersion],
                        @"The revoke URL should contain the SDK version parameter.");
  XCTAssertEqualObjects([self valueForQueryItemName:kEnvironmentLoggingParameter
                                            inArray:queryItems],
                        [GIDSignInPreferences environment],
                        @"The revoke URL should contain the environment parameter.");
  XCTAssertEqualObjects([self valueForQueryItemName:@"token" inArray:queryItems],
                        kAccessToken, @"The revoke URL should contain the 'token' parameter.");
}

- (void)testWrapperIdentifier_AbsentFromRevokeURLWhenUnset {
  [GIDSignInPreferences resetWrapperIdentifier];

  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:kAccessToken] accessToken];

  [_signIn disconnectWithCompletion:nil];

  XCTAssertTrue([self isFetcherStarted], @"should start fetching");
  NSURL *url = [self fetchedURL];
  NSURLComponents *components = [NSURLComponents componentsWithURL:url
                                           resolvingAgainstBaseURL:NO];
  NSArray<NSURLQueryItem *> *queryItems = components.queryItems;

  XCTAssertNil([self valueForQueryItemName:@"gidwrapper" inArray:queryItems],
               @"The revoke URL should not contain the 'gidwrapper' parameter when unset.");
  XCTAssertEqualObjects([self valueForQueryItemName:kSDKVersionLoggingParameter inArray:queryItems],
                        [GIDSignInPreferences sdkVersion],
                        @"The revoke URL should still contain the SDK version parameter.");
  XCTAssertEqualObjects([self valueForQueryItemName:kEnvironmentLoggingParameter
                                            inArray:queryItems],
                        [GIDSignInPreferences environment],
                        @"The revoke URL should still contain the environment parameter.");
  XCTAssertEqualObjects([self valueForQueryItemName:@"token" inArray:queryItems],
                        kAccessToken,
                        @"The revoke URL should still contain the 'token' parameter.");
}

- (void)testOAuthLogin_ConsentCanceled {
  [self OAuthLoginWithAddScopesFlow:NO
                          authError:@"access_denied"
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];
  [self waitForExpectationsWithTimeout:1 handler:nil];
  XCTAssertTrue(_completionCalled, @"should call delegate");
  XCTAssertEqual(_authError.code, kGIDSignInErrorCodeCanceled);
}

- (void)testOAuthLogin_ModalCanceled {
  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:YES];
  [self waitForExpectationsWithTimeout:1 handler:nil];
  XCTAssertTrue(_completionCalled, @"should call delegate");
  XCTAssertEqual(_authError.code, kGIDSignInErrorCodeCanceled);
}

- (void)testOAuthLogin_KeychainError {
  // This error is going be overidden by `-[GIDSignIn errorWithString:code:]`
  // We just need to fill in the error so that happens.
  NSError *keychainError = [NSError errorWithDomain:@"com.googleSignIn.throwAway"
                                               code:1
                                           userInfo:nil];
  OCMStub(
    [_keychainStore saveAuthSession:OCMOCK_ANY error:[OCMArg setTo:keychainError]]
  ).andDo(^(NSInvocation *invocation) {
    self->_keychainSaved = self->_saveAuthorizationReturnValue;
  });
  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:YES
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];
  [self waitForExpectationsWithTimeout:1 handler:nil];
  XCTAssertFalse(_keychainSaved, @"should save to keychain");
  XCTAssertTrue(_completionCalled, @"should call delegate");
  XCTAssertEqualObjects(_authError.domain, kGIDSignInErrorDomain);
  XCTAssertEqual(_authError.code, kGIDSignInErrorCodeKeychain);
}

- (void)testOAuthLogin_Claims_FailsWithError {
  GIDClaim *authTimeClaim = [GIDClaim authTimeClaim];
  GIDClaim *essentialAuthTimeClaim = [GIDClaim essentialAuthTimeClaim];
  NSSet *conflictingClaims = [NSSet setWithObjects:authTimeClaim, essentialAuthTimeClaim, nil];

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                        claimsError:YES
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO
                useAdditionalScopes:NO
                   additionalScopes:nil
                        manualNonce:nil
                             claims:conflictingClaims];

  // Wait for the completion handler to be called
  [self waitForExpectationsWithTimeout:1.0 handler:nil];
  XCTAssertNotNil(_authError, @"An error object should have been returned.");
  XCTAssertEqual(_authError.code, kGIDSignInErrorCodeAmbiguousClaims,
                 @"The error code should be for ambiguous claims.");
  XCTAssertEqualObjects(_authError.domain, kGIDSignInErrorDomain,
                        @"The error domain should be the GIDSignIn error domain.");
  XCTAssertEqualObjects(_authError.localizedDescription, kGIDClaimErrorDescription,
                        @"The error description should clearly explain the ambiguity.");
}

- (void)testSignOut {
#if TARGET_OS_IOS || !TARGET_OS_MACCATALYST
//  OCMStub([_authorization authState]).andReturn(_authState);
#endif // TARGET_OS_IOS || !TARGET_OS_MACCATALYST
  OCMStub(
    [_keychainStore saveAuthSession:OCMOCK_ANY error:OCMArg.anyObjectRef]
  ).andDo(^(NSInvocation *invocation) {
    self->_keychainSaved = self->_saveAuthorizationReturnValue;
  });

  // Sign in a user so that we can then sign them out.
  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:YES
                     oldAccessToken:NO
                        modalCancel:NO];

  XCTAssertNotNil(_signIn.currentUser);

  [_signIn signOut];
  XCTAssertNil(_signIn.currentUser, @"should not have a current user");
  XCTAssertTrue(_keychainRemoved, @"should remove keychain");

  OCMVerify([_keychainStore removeAuthSessionWithError:OCMArg.anyObjectRef]);
}

- (void)testNotHandleWrongScheme {
  XCTAssertFalse([_signIn handleURL:[NSURL URLWithString:kWrongSchemeURL]],
                 @"should not handle URL");
  XCTAssertFalse(_keychainSaved, @"should not save to keychain");
  XCTAssertFalse(_completionCalled, @"should not call delegate");
}

- (void)testNotHandleWrongPath {
  XCTAssertFalse([_signIn handleURL:[NSURL URLWithString:kWrongPathURL]], @"should not handle URL");
  XCTAssertFalse(_keychainSaved, @"should not save to keychain");
  XCTAssertFalse(_completionCalled, @"should not call delegate");
}

#pragma mark - Test Fresh Install

- (void)testFreshInstall_removesKeychainEntries {
  // Simulate that the app has been deleted and the key removed from the test user defaults.
  [_testUserDefaults removeObjectForKey:kAppHasRunBeforeKey];
  // Initialization should check `isFreshInstall`.
  GIDSignIn *signIn = [[GIDSignIn alloc] initWithKeychainStore:_keychainStore
                                     authStateMigrationService:_authStateMigrationService
                                                        bundle:_fakeMainBundle
                                                  userDefaults:_testUserDefaults
                                          authorizationService:_oidAuthorizationService
                                                fetcherService:_fetcherService];
  // If `isFreshInstall`, keychain entries should be removed.
  XCTAssertNotNil(signIn);
  XCTAssertTrue(self->_keychainRemoved);
}

#pragma mark - Tests - disconnectWithCallback:

// Verifies disconnect calls callback with no errors if access token is present.
- (void)testDisconnect_accessToken {
  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:kAccessToken] accessToken];
  XCTestExpectation *accessTokenExpectation =
      [self expectationWithDescription:@"Callback called with nil error"];
  [_signIn disconnectWithCompletion:^(NSError * _Nullable error) {
    if (error == nil) {
      [accessTokenExpectation fulfill];
    }
  }];
  [self verifyAndRevokeToken:kAccessToken
                 hasCallback:YES
      waitingForExpectations:@[accessTokenExpectation]];
  [_authorization verify];
  [_authState verify];
  [_tokenResponse verify];
}

// Verifies disconnect if access token is present.
- (void)testDisconnectNoCallback_accessToken {
  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:kAccessToken] accessToken];
  [_signIn disconnectWithCompletion:nil];
  [self verifyAndRevokeToken:kAccessToken hasCallback:NO waitingForExpectations:@[]];
  [_authorization verify];
  [_authState verify];
  [_tokenResponse verify];
}

// Verifies a token containing characters that are reserved in a URL query is percent-encoded
// in the revoke URL, so that it arrives at the server intact.
- (void)testDisconnectNoCallback_tokenWithReservedCharacters {
  NSString *tokenWithReservedCharacters = @"token&with=reserved#characters";
  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:tokenWithReservedCharacters] accessToken];
  [_signIn disconnectWithCompletion:nil];
  [self verifyAndRevokeToken:tokenWithReservedCharacters
                 hasCallback:NO
      waitingForExpectations:@[]];
  [_authorization verify];
  [_authState verify];
  [_tokenResponse verify];
}

// OAuth parameters use application/x-www-form-urlencoded (RFC 6749 Appendix B), where "+"
// means a space, so a literal "+" in a token is sent as "%2B" even though RFC 3986
// would permit it unescaped in a query.
- (void)testDisconnectNoCallback_tokenWithPlusCharacter {
  NSString *tokenWithPlusCharacter = @"token+with+plus";
  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:tokenWithPlusCharacter] accessToken];
  [_signIn disconnectWithCompletion:nil];

  XCTAssertTrue([self isFetcherStarted], @"should start fetching");
  NSURL *url = [self fetchedURL];
  XCTAssertEqualObjects([url scheme], @"https", @"scheme must match");
  XCTAssertEqualObjects([url host], @"accounts.google.com", @"host must match");
  XCTAssertEqualObjects([url path], @"/o/oauth2/revoke", @"path must match");

  NSString *query = [[self fetchedURL] query];
  XCTAssertTrue([query containsString:@"token=token%2Bwith%2Bplus"],
                @"'+' should be percent-encoded in the query string");
  XCTAssertFalse([query containsString:@"token=token+with+plus"],
                 @"'+' should not be literal in the query string");

  NSURLComponents *components =
      [NSURLComponents componentsWithURL:[self fetchedURL] resolvingAgainstBaseURL:NO];
  NSURLQueryItem *tokenItem;
  for (NSURLQueryItem *item in components.queryItems) {
    if ([item.name isEqualToString:@"token"]) {
      tokenItem = item;
      break;
    }
  }
  XCTAssertEqualObjects(tokenItem.value, tokenWithPlusCharacter);

  [self didFetch:nil error:nil];
  XCTAssertTrue(_keychainRemoved, @"should clear saved keychain name");

  [_authorization verify];
  [_authState verify];
  [_tokenResponse verify];
}

// Guard the "+" to "%2B" rewrite, which is only safe if a space encodes as "%20", never as "+".
// Whilst this is technically testing Foundation behaviour, it's undocumented behaviour.
- (void)testDisconnectNoCallback_tokenWithSpace {
  NSString *tokenWithSpace = @"token with space";
  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:tokenWithSpace] accessToken];
  [_signIn disconnectWithCompletion:nil];

  NSString *query = [[self fetchedURL] query];
  XCTAssertTrue([query containsString:@"token=token%20with%20space"],
                @"a space should be percent-encoded in the query string");
  XCTAssertFalse([query containsString:@"+"], @"a space should never be encoded as '+'");

  [self didFetch:nil error:nil];
  XCTAssertTrue(_keychainRemoved, @"should clear saved keychain name");
  [_authorization verify];
  [_authState verify];
  [_tokenResponse verify];
}

// Round-trip the revoke URL through OIDURLQueryComponent, a pretend server, to check "+" survives.
- (void)testDisconnectNoCallback_tokenWithPlusCharacterFormDecoded {
  NSString *tokenWithPlusCharacter = @"token+with+plus";
  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:tokenWithPlusCharacter] accessToken];
  [_signIn disconnectWithCompletion:nil];

  [self verifyAndRevokeToken:tokenWithPlusCharacter
                 hasCallback:NO
      waitingForExpectations:@[]];
  [_authorization verify];
  [_authState verify];
  [_tokenResponse verify];
}

// Verifies disconnect calls callback with no errors if refresh token is present.
- (void)testDisconnect_refreshToken {
  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:nil] accessToken];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:kRefreshToken] refreshToken];
  XCTestExpectation *refreshTokenExpectation =
      [self expectationWithDescription:@"Callback called with nil error"];
  [_signIn disconnectWithCompletion:^(NSError * _Nullable error) {
    if (error == nil) {
      [refreshTokenExpectation fulfill];
    }
  }];
  [self verifyAndRevokeToken:kRefreshToken
                 hasCallback:YES
      waitingForExpectations:@[refreshTokenExpectation]];
  [_authorization verify];
  [_authState verify];
  [_tokenResponse verify];
}

// Verifies disconnect errors are passed along to the callback.
- (void)testDisconnect_errors {
  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:kAccessToken] accessToken];
  XCTestExpectation *errorExpectation =
      [self expectationWithDescription:@"Callback called with an error"];
  [_signIn disconnectWithCompletion:^(NSError * _Nullable error) {
    if (error != nil) {
      [errorExpectation fulfill];
    }
  }];
  XCTAssertTrue([self isFetcherStarted], @"should start fetching");
  // Emulate result back from server.
  NSError *error = [self error];
  [self didFetch:nil error:error];
  [self waitForExpectations:@[errorExpectation] timeout:1];
  [_authorization verify];
  [_authState verify];
  [_tokenResponse verify];
}

// Verifies disconnect with errors
- (void)testDisconnectNoCallback_errors {
  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:kAccessToken] accessToken];
  [_signIn disconnectWithCompletion:nil];
  XCTAssertTrue([self isFetcherStarted], @"should start fetching");
  // Emulate result back from server.
  NSError *error = [self error];
  [self didFetch:nil error:error];
  [_authorization verify];
  [_authState verify];
  [_tokenResponse verify];
}


// Verifies disconnect calls callback with no errors and clears keychain if no tokens are present.
- (void)testDisconnect_noTokens {
  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:nil] accessToken];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:nil] refreshToken];
  XCTestExpectation *noTokensExpectation =
      [self expectationWithDescription:@"Callback called with nil error"];
  [_signIn disconnectWithCompletion:^(NSError * _Nullable error) {
    if (error == nil) {
      [noTokensExpectation fulfill];
    }
  }];
  [self waitForExpectations:@[noTokensExpectation] timeout:1];
  XCTAssertFalse([self isFetcherStarted], @"should not fetch");
  XCTAssertTrue(_keychainRemoved, @"keychain should be removed");
  [_authorization verify];
  [_authState verify];
  [_tokenResponse verify];
}

// Verifies disconnect clears keychain if no tokens are present.
- (void)testDisconnectNoCallback_noTokens {
  [[[_authorization expect] andReturn:_authState] authState];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:nil] accessToken];
  [[[_authState expect] andReturn:_tokenResponse] lastTokenResponse];
  [[[_tokenResponse expect] andReturn:nil] refreshToken];
  [_signIn disconnectWithCompletion:nil];
  XCTAssertFalse([self isFetcherStarted], @"should not fetch");
  XCTAssertTrue(_keychainRemoved, @"keychain should be removed");
  [_authorization verify];
  [_authState verify];
  [_tokenResponse verify];
}

- (void)testPresentingViewControllerException {
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
  _presentingViewController = nil;
#elif TARGET_OS_OSX
  _presentingWindow = nil;
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST


#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
  XCTAssertThrows([_signIn signInWithPresentingViewController:_presentingViewController
#elif TARGET_OS_OSX
  XCTAssertThrows([_signIn signInWithPresentingWindow:_presentingWindow
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
                                                 hint:_hint
                                           completion:_completion]);
}

- (void)testClientIDMissingException {
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wnonnull"
  _signIn.configuration = [[GIDConfiguration alloc] initWithClientID:nil];
#pragma GCC diagnostic pop
  BOOL threw = NO;
  @try {
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
    [_signIn signInWithPresentingViewController:_presentingViewController
#elif TARGET_OS_OSX
    [_signIn signInWithPresentingWindow:_presentingWindow
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
                             completion:nil];
  } @catch (NSException *exception) {
    threw = YES;
    XCTAssertEqualObjects(exception.description,
                          @"You must specify |clientID| in |GIDConfiguration|");
  } @finally {
  }
  XCTAssert(threw);
}

- (void)testSchemesNotSupportedException {
  [_fakeMainBundle fakeMissingAllSchemes];
  BOOL threw = NO;
  @try {
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
    [_signIn signInWithPresentingViewController:_presentingViewController
#elif TARGET_OS_OSX
    [_signIn signInWithPresentingWindow:_presentingWindow
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
                                   hint:_hint
                             completion:_completion];
  } @catch (NSException *exception) {
    threw = YES;
    XCTAssertEqualObjects(exception.description,
                          @"Your app is missing support for the following URL schemes: "
                          "fakeclientid");
  } @finally {
  }
  XCTAssert(threw);
}

#pragma mark - Restarting Authentication Tests

// Verifies that URL is not handled if there is no pending sign-in
- (void)testRequiringPendingSignIn {
  BOOL result = [_signIn handleURL:[NSURL URLWithString:kEMMRestartAuthURL]];
  XCTAssertFalse(result);
}

#pragma mark - EMM tests

#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST

- (void)testEmmSupportRequestParameters {
  OCMStub(
    [_keychainStore saveAuthSession:OCMOCK_ANY error:OCMArg.anyObjectRef]
  ).andDo(^(NSInvocation *invocation) {
    self->_keychainSaved = self->_saveAuthorizationReturnValue;
  });

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];

  NSString *systemName = [UIDevice currentDevice].systemName;
  if ([systemName isEqualToString:@"iPhone OS"]) {
    systemName = @"iOS";
  }
  NSString *expectedOSVersion = [NSString stringWithFormat:@"%@ %@",
      systemName, [UIDevice currentDevice].systemVersion];
  NSDictionary<NSString *, NSObject *> *authParams =
      _savedAuthorizationRequest.additionalParameters;
  NSDictionary<NSString *, NSString *> *tokenParams = _savedTokenRequest.additionalParameters;
  if (_isEligibleForEMM) {
    XCTAssertEqualObjects(authParams[@"emm_support"], kEMMSupport,
                          @"EMM support should match in auth request");
    XCTAssertEqualObjects(authParams[@"device_os"], expectedOSVersion,
                          @"OS version should match in auth request");
    XCTAssertEqualObjects(tokenParams[@"emm_support"], kEMMSupport,
                          @"EMM support should match in token request");
    XCTAssertEqualObjects(tokenParams[@"device_os"],
                          expectedOSVersion,
                          @"OS version should match in token request");
    XCTAssertNil(tokenParams[@"emm_passcode_info"],
                 @"no passcode info should be in token request");
  } else {
    XCTAssertNil(authParams[@"emm_support"],
                 @"EMM support should not be in auth request for unsupported OS");
    XCTAssertNil(authParams[@"device_os"],
                 @"OS version should not be in auth request for unsupported OS");
    XCTAssertNil(tokenParams[@"emm_support"],
                 @"EMM support should not be in token request for unsupported OS");
    XCTAssertNil(tokenParams[@"device_os"],
                 @"OS version should not be in token request for unsupported OS");
    XCTAssertNil(tokenParams[@"emm_passcode_info"],
                 @"passcode info should not be in token request for unsupported OS");
  }
}

- (void)testEmmPasscodeInfo {
  OCMStub(
    [_keychainStore saveAuthSession:OCMOCK_ANY error:OCMArg.anyObjectRef]
  ).andDo(^(NSInvocation *invocation) {
    self->_keychainSaved = self->_saveAuthorizationReturnValue;
  });

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:nil
            emmPasscodeInfoRequired:YES
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];
  NSDictionary<NSString *, NSString *> *tokenParams = _savedTokenRequest.additionalParameters;
  if (_isEligibleForEMM) {
    XCTAssertNotNil(tokenParams[@"emm_passcode_info"],
                    @"passcode info should be in token request");
  } else {
    XCTAssertNil(tokenParams[@"emm_passcode_info"],
                 @"passcode info should not be in token request for unsupported OS");
  }
}

- (void)testAuthEndpointEMMError {
  if (!_isEligibleForEMM) {
    return;
  }

  id mockEMMErrorHandler = OCMStrictClassMock([GIDEMMErrorHandler class]);
  [[[mockEMMErrorHandler stub] andReturn:mockEMMErrorHandler] sharedInstance];
  __block void (^completion)(BOOL handled);
  NSDictionary<NSString *, NSString *> *callbackParams = @{ @"error" : @"EMM Specific Error" };
  [[mockEMMErrorHandler expect]
      handleErrorFromResponse:callbackParams completion:SAVE_TO_ARG_BLOCK(completion)];


  [self OAuthLoginWithAddScopesFlow:NO
                          authError:callbackParams[@"error"]
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];

  [mockEMMErrorHandler verify];
  [mockEMMErrorHandler stopMocking];
  completion(YES);

  [self waitForExpectationsWithTimeout:1 handler:nil];

  XCTAssertFalse(_keychainSaved, @"should not save to keychain");
  XCTAssertTrue(_completionCalled, @"should call delegate");
  XCTAssertNotNil(_authError, @"should have error");
  XCTAssertEqualObjects(_authError.domain, kGIDSignInErrorDomain);
  XCTAssertEqual(_authError.code, kGIDSignInErrorCodeEMM);
  XCTAssertNil(_signIn.currentUser, @"should not have current user");
}

// Verifies that an authorization error the EMM handler declines is reported as unknown.
- (void)testAuthEndpointEMMError_NotHandled {
  if (!_isEligibleForEMM) {
    return;
  }

  id mockEMMErrorHandler = OCMStrictClassMock([GIDEMMErrorHandler class]);
  [[[mockEMMErrorHandler stub] andReturn:mockEMMErrorHandler] sharedInstance];
  __block void (^completion)(BOOL handled);
  NSDictionary<NSString *, NSString *> *callbackParams = @{ @"error" : @"invalid_request" };
  [[mockEMMErrorHandler expect]
      handleErrorFromResponse:callbackParams completion:SAVE_TO_ARG_BLOCK(completion)];

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:callbackParams[@"error"]
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];

  [mockEMMErrorHandler verify];
  [mockEMMErrorHandler stopMocking];
  completion(NO);

  [self waitForExpectationsWithTimeout:1 handler:nil];

  XCTAssertFalse(_keychainSaved, @"should not save to keychain");
  XCTAssertTrue(_completionCalled, @"should call delegate");
  XCTAssertNotNil(_authError, @"should have error");
  XCTAssertEqualObjects(_authError.domain, kGIDSignInErrorDomain);
  XCTAssertEqual(_authError.code, kGIDSignInErrorCodeUnknown);
  XCTAssertNil(_signIn.currentUser, @"should not have current user");
}

// Verifies that access_denied is reported as canceled even when the EMM handler claims it.
- (void)testAuthEndpointEMMError_AccessDeniedTakesPriority {
  if (!_isEligibleForEMM) {
    return;
  }

  id mockEMMErrorHandler = OCMStrictClassMock([GIDEMMErrorHandler class]);
  [[[mockEMMErrorHandler stub] andReturn:mockEMMErrorHandler] sharedInstance];
  __block void (^completion)(BOOL handled);
  NSDictionary<NSString *, NSString *> *callbackParams = @{ @"error" : @"access_denied" };
  [[mockEMMErrorHandler expect]
      handleErrorFromResponse:callbackParams completion:SAVE_TO_ARG_BLOCK(completion)];

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:callbackParams[@"error"]
                         tokenError:nil
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];

  [mockEMMErrorHandler verify];
  [mockEMMErrorHandler stopMocking];
  completion(YES);

  [self waitForExpectationsWithTimeout:1 handler:nil];

  XCTAssertTrue(_completionCalled, @"should call delegate");
  XCTAssertEqualObjects(_authError.domain, kGIDSignInErrorDomain);
  XCTAssertEqual(_authError.code, kGIDSignInErrorCodeCanceled);
  XCTAssertNil(_signIn.currentUser, @"should not have current user");
}

- (void)testTokenEndpointEMMError {
  if (!_isEligibleForEMM) {
    return;
  }

  __block void (^completion)(NSError *);
  NSDictionary *errorJSON = @{ @"error" : @"EMM Specific Error" };
  NSError *emmError = [NSError errorWithDomain:@"anydomain"
                                          code:12345
                                      userInfo:@{ OIDOAuthErrorFieldError : errorJSON }];
  id emmSupport = OCMStrictClassMock([GIDEMMSupport class]);
  [[[emmSupport expect] classMethod] handleTokenFetchEMMError:emmError
                                                   completion:SAVE_TO_ARG_BLOCK(completion)];

  [self OAuthLoginWithAddScopesFlow:NO
                          authError:nil
                         tokenError:emmError
            emmPasscodeInfoRequired:NO
               claimsAsJSONRequired:NO
                      keychainError:NO
                     restoredSignIn:NO
                     oldAccessToken:NO
                        modalCancel:NO];

  NSError *handledError = [NSError errorWithDomain:kGIDSignInErrorDomain
                                              code:kGIDSignInErrorCodeEMM
                                          userInfo:emmError.userInfo];

  completion(handledError);

  [self waitForExpectationsWithTimeout:1 handler:nil];

  [emmSupport verify];
  XCTAssertFalse(_keychainSaved, @"should not save to keychain");
  XCTAssertTrue(_completionCalled, @"should call delegate");
  XCTAssertNotNil(_authError, @"should have error");
  XCTAssertEqualObjects(_authError.domain, kGIDSignInErrorDomain);
  XCTAssertEqual(_authError.code, kGIDSignInErrorCodeEMM);
  XCTAssertNil(_signIn.currentUser, @"should not have current user");
}

#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST

#pragma mark - Helpers

// Returns the value for the query item with the given name in the array of query items.
- (nullable NSString *)valueForQueryItemName:(NSString *)name
                                     inArray:(NSArray<NSURLQueryItem *> *)queryItems {
  for (NSURLQueryItem *item in queryItems) {
    if ([item.name isEqualToString:name]) {
      return item.value;
    }
  }
  return nil;
}

// Whether or not a fetcher has been started.
- (BOOL)isFetcherStarted {
  NSUInteger count = _fetcherService.fetchers.count;
  XCTAssertTrue(count <= 1, @"Only one fetcher is supported");
  return !!count;
}

// Gets the URL being fetched.
- (NSURL *)fetchedURL {
  return [_fetcherService.fetchers[0] requestURL];
}

// Emulates server returning the data as in JSON.
- (void)didFetch:(id)dataObject error:(NSError *)error {
  NSData *data = nil;
  if (dataObject) {
    NSError *jsonError = nil;
    data = [NSJSONSerialization dataWithJSONObject:dataObject
                                           options:0
                                             error:&jsonError];
    XCTAssertNil(jsonError, @"must provide valid data");
  }
  [_fetcherService.fetchers[0] didFinishWithData:data error:error];
}

- (NSError *)error {
  return [NSError errorWithDomain:kErrorDomain code:kErrorCode userInfo:nil];
}

// Verifies a fetcher has started for revoking token and emulates a server response.
- (void)verifyAndRevokeToken:(NSString *)token
                 hasCallback:(BOOL)hasCallback
      waitingForExpectations:(NSArray<XCTestExpectation *> *)expectations {
  XCTAssertTrue([self isFetcherStarted], @"should start fetching");
  NSURL *url = [self fetchedURL];
  XCTAssertEqualObjects([url scheme], @"https", @"scheme must match");
  XCTAssertEqualObjects([url host], @"accounts.google.com", @"host must match");
  XCTAssertEqualObjects([url path], @"/o/oauth2/revoke", @"path must match");
  OIDURLQueryComponent *queryComponent = [[OIDURLQueryComponent alloc] initWithURL:url];
  NSDictionary<NSString *, NSObject<NSCopying> *> *params = queryComponent.dictionaryValue;
  XCTAssertEqualObjects([params valueForKey:@"token"], token,
                        @"token parameter should match");
  XCTAssertEqualObjects([params valueForKey:kSDKVersionLoggingParameter],
                        [GIDSignInPreferences sdkVersion],
                        @"SDK version logging parameter should match");
  XCTAssertEqualObjects([params valueForKey:kEnvironmentLoggingParameter],
                        [GIDSignInPreferences environment],
                        @"Environment logging parameter should match");
  // Emulate result back from server.
  [self didFetch:nil error:nil];
  XCTAssertTrue(_keychainRemoved, @"should clear saved keychain name");
  if (hasCallback) {
    [self waitForExpectations:expectations timeout:1];
  }
}

- (void)OAuthLoginWithAddScopesFlow:(BOOL)addScopesFlow
                          authError:(NSString *)authError
                         tokenError:(NSError *)tokenError
            emmPasscodeInfoRequired:(BOOL)emmPasscodeInfoRequired
               claimsAsJSONRequired:(BOOL)claimsAsJSONRequired
                      keychainError:(BOOL)keychainError
                     restoredSignIn:(BOOL)restoredSignIn
                     oldAccessToken:(BOOL)oldAccessToken
                        modalCancel:(BOOL)modalCancel {
  [self OAuthLoginWithAddScopesFlow:addScopesFlow
                          authError:authError
                         tokenError:tokenError
            emmPasscodeInfoRequired:emmPasscodeInfoRequired
               claimsAsJSONRequired:claimsAsJSONRequired
                      keychainError:keychainError
                        claimsError:NO
                     restoredSignIn:restoredSignIn
                     oldAccessToken:oldAccessToken
                        modalCancel:modalCancel
                useAdditionalScopes:NO
                   additionalScopes:nil
                        manualNonce:nil
                             claims:nil];
}

// The authorization flow with parameters to control which branches to take.
- (void)OAuthLoginWithAddScopesFlow:(BOOL)addScopesFlow
                          authError:(NSString *)authError
                         tokenError:(NSError *)tokenError
            emmPasscodeInfoRequired:(BOOL)emmPasscodeInfoRequired
               claimsAsJSONRequired:(BOOL)claimsAsJSONRequired
                      keychainError:(BOOL)keychainError
                        claimsError:(BOOL)claimsError
                     restoredSignIn:(BOOL)restoredSignIn
                     oldAccessToken:(BOOL)oldAccessToken
                        modalCancel:(BOOL)modalCancel
                useAdditionalScopes:(BOOL)useAdditionalScopes
                   additionalScopes:(NSArray *)additionalScopes
                        manualNonce:(NSString *)nonce
                             claims:(NSSet *)claims {
  if (restoredSignIn) {
    // clearAndAuthenticateWithOptions
    [[[_authorization expect] andReturn:_authState] authState];
    BOOL isAuthorized = restoredSignIn;
    [[[_authState expect] andReturnValue:[NSNumber numberWithBool:isAuthorized]] isAuthorized];
  }

  NSDictionary<NSString *, NSString *> *additionalParameters =
      [self additionalParametersWithEMMPasscodeInfoRequired:emmPasscodeInfoRequired
                                       claimsAsJSONRequired:claimsAsJSONRequired];
  OIDAuthorizationResponse *authResponse =
      [OIDAuthorizationResponse testInstanceWithAdditionalParameters:additionalParameters
                                                               nonce:nonce
                                                         errorString:authError];

  NSString *idToken = claims ? [OIDTokenResponse fatIDTokenWithClaims] : [OIDTokenResponse fatIDToken];
  OIDTokenResponse *tokenResponse =
      [OIDTokenResponse testInstanceWithIDToken:idToken
                                    accessToken:restoredSignIn ? kAccessToken : nil
                                      expiresIn:oldAccessToken ? @(300) : nil
                                   refreshToken:kRefreshToken
                                   tokenRequest:nil];

  if (claims) {
    // Creating this stub to use `currentUser.idToken`.
    id mockIDToken = OCMClassMock([GIDToken class]);
    OCMStub([mockIDToken tokenString]).andReturn(tokenResponse.idToken);
    OCMStub([_user idToken]).andReturn(mockIDToken);
  }

  OIDTokenRequest *tokenRequest = [[OIDTokenRequest alloc]
      initWithConfiguration:authResponse.request.configuration
                  grantType:OIDGrantTypeRefreshToken
          authorizationCode:nil
                redirectURL:nil
                   clientID:authResponse.request.clientID
               clientSecret:authResponse.request.clientSecret
                      scope:nil
               refreshToken:kRefreshToken
               codeVerifier:nil
       additionalParameters:tokenResponse.request.additionalParameters];

  if (restoredSignIn) {
    // maybeFetchToken
    [[[_authState expect] andReturn:tokenResponse] lastTokenResponse];
    [[[_authState expect] andReturn:tokenResponse] lastTokenResponse];
    if (oldAccessToken) {
#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST
      // Corresponds to EMM support
      [[[_authState expect] andReturn:authResponse] lastAuthorizationResponse];
#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST
      [[[_authState expect] andReturn:tokenResponse] lastTokenResponse];
      [[[_authState expect] andReturn:tokenResponse] lastTokenResponse];
      [[[_authState expect] andReturn:tokenRequest]
          tokenRefreshRequestWithAdditionalParameters:[OCMArg any]];
    }
  } else {
    XCTestExpectation *newAccessTokenExpectation =
        [self expectationWithDescription:@"Callback called"];
    GIDSignInCompletion completion = ^(GIDSignInResult *_Nullable signInResult,
                                       NSError * _Nullable error) {
      [newAccessTokenExpectation fulfill];
      if (signInResult) {
        XCTAssertEqualObjects(signInResult.serverAuthCode, kServerAuthCode);
      } else {
        XCTAssertNotNil(error, @"Should have an error if the signInResult is nil");
      }
      XCTAssertFalse(self->_completionCalled, @"callback already called");
      self->_completionCalled = YES;
      self->_authError = error;
    };
    if (addScopesFlow) {
      [[[_authState expect] andReturn:authResponse] lastAuthorizationResponse];
      [_signIn addScopes:@[kNewScope]
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
        presentingViewController:_presentingViewController
#elif TARGET_OS_OSX
        presentingWindow:_presentingWindow
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
              completion:completion];
    } else {
      if (useAdditionalScopes) {
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
        [_signIn signInWithPresentingViewController:_presentingViewController
#elif TARGET_OS_OSX
        [_signIn signInWithPresentingWindow:_presentingWindow
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
                                       hint:_hint
                           additionalScopes:additionalScopes
                                 completion:completion];
      } else {
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
        [_signIn signInWithPresentingViewController:_presentingViewController
#elif TARGET_OS_OSX
        [_signIn signInWithPresentingWindow:_presentingWindow
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
                                       hint:_hint
                           additionalScopes:nil
                                      nonce:nonce
                                     claims:claims
                                 completion:completion];
      }
    }

    // When token claims are invalid, sign-in fails skipping the entire authorization flow.
    // Thus, no need to verify `_authorization` or `_authState` as they won't be generated.
    if (claimsError) {
      return;
    }

    [_authorization verify];
    [_authState verify];

    XCTAssertNotNil(_savedAuthorizationRequest);
    NSDictionary<NSString *, NSObject *> *params = _savedAuthorizationRequest.additionalParameters;
    XCTAssertEqualObjects(params[@"include_granted_scopes"], @"true");
    XCTAssertEqualObjects(params[kSDKVersionLoggingParameter], [GIDSignInPreferences sdkVersion]);
    XCTAssertEqualObjects(params[kEnvironmentLoggingParameter], [GIDSignInPreferences environment]);
    XCTAssertNotNil(_savedAuthorizationCallback);
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
    XCTAssertEqual(_savedPresentingViewController, _presentingViewController);
#elif TARGET_OS_OSX
    XCTAssertEqual(_savedPresentingWindow, _presentingWindow);
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST

    // maybeFetchToken
    if (!(authError || modalCancel)) {
      [[[_authState expect] andReturn:nil] lastTokenResponse];
#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST
      // Corresponds to EMM support
      [[[_authState expect] andReturn:authResponse] lastAuthorizationResponse];
#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST
      [[[_authState expect] andReturn:nil] lastTokenResponse];
      [[[_authState expect] andReturn:authResponse] lastAuthorizationResponse];
      [[[_authState expect] andReturn:authResponse] lastAuthorizationResponse];
    }

    // Simulate auth endpoint response
    if (modalCancel) {
      NSError *error = [NSError errorWithDomain:OIDGeneralErrorDomain
                                           code:OIDErrorCodeUserCanceledAuthorizationFlow
                                       userInfo:nil];
      _savedAuthorizationCallback(nil, error);
    } else {
      _savedAuthorizationCallback(authResponse, nil);
    }

    if (authError || modalCancel) {
      return;
    }
    [_authState verify];
  }

  if (restoredSignIn && oldAccessToken) {
    XCTestExpectation *callbackShouldBeCalledExpectation =
        [self expectationWithDescription:@"Callback should be called"];
    [_signIn restorePreviousSignInWithCompletion:^(GIDGoogleUser * _Nullable user,
                                                   NSError * _Nullable error) {
      [callbackShouldBeCalledExpectation fulfill];
      XCTAssertNil(error, @"should have no error");
    }];
  }

  if (!restoredSignIn || (restoredSignIn && oldAccessToken)) {
    XCTAssertNotNil(_savedTokenRequest);
    XCTAssertNotNil(_savedTokenCallback);

    // OIDTokenCallback
    if (tokenError) {
      [[_authState expect] updateWithTokenResponse:nil error:tokenError];
    } else {
      [[_authState expect] updateWithTokenResponse:[OCMArg any] error:nil];
    }
  }

  if (tokenError) {
    _savedTokenCallback(nil, tokenError);
    return;
  }

  // DecodeIdTokenCallback
  [[[_authState expect] andReturn:tokenResponse] lastTokenResponse];

  // SaveAuthCallback
  __block OIDAuthState *authState;
  __block OIDTokenResponse *updatedTokenResponse;
  __block OIDAuthorizationResponse *updatedAuthorizationResponse;
  __block GIDProfileData *profileData;

  if (keychainError) {
    _saveAuthorizationReturnValue = NO;
  } else {
    if (addScopesFlow) {
      [[[_authState expect] andReturn:authResponse] lastAuthorizationResponse];
      [[[_authState expect] andReturn:tokenResponse] lastTokenResponse];
      [[_user expect] updateWithTokenResponse:SAVE_TO_ARG_BLOCK(updatedTokenResponse)
                        authorizationResponse:SAVE_TO_ARG_BLOCK(updatedAuthorizationResponse)
                                  profileData:SAVE_TO_ARG_BLOCK(profileData)];
    } else {
      [[[_user expect] andReturn:_user] alloc];
      (void)[[[_user expect] andReturn:_user] initWithAuthState:SAVE_TO_ARG_BLOCK(authState)
                                                    profileData:SAVE_TO_ARG_BLOCK(profileData)
                                           authorizationService:OCMOCK_ANY];
    }
  }

  // CompletionCallback - mock server auth code parsing
  if (!keychainError) {
    [[[_authState expect] andReturn:tokenResponse] lastTokenResponse];
  }

  if (restoredSignIn && !oldAccessToken) {
    XCTestExpectation *restoredSignInExpectation = [self expectationWithDescription:@"Callback should be called"];
    [_signIn restorePreviousSignInWithCompletion:^(GIDGoogleUser * _Nullable user,
                                                   NSError * _Nullable error) {
      [restoredSignInExpectation fulfill];
      XCTAssertNil(error, @"should have no error");
    }];
  } else {
    // Simulate token endpoint response.
    _savedTokenCallback(tokenResponse, nil);
  }

  if (keychainError) {
    return;
  }
  [self waitForExpectationsWithTimeout:1 handler:nil];

  [_authState verify];

  XCTAssertTrue(_keychainSaved, @"should save to keychain");
  if (addScopesFlow) {
    XCTAssertNotNil(updatedTokenResponse);
    XCTAssertNotNil(updatedAuthorizationResponse);
  } else {
    XCTAssertNotNil(authState);
  }
  // Check fat ID token decoding
  XCTAssertEqualObjects(profileData.name, kFatName);
  XCTAssertEqualObjects(profileData.givenName, kFatGivenName);
  XCTAssertEqualObjects(profileData.familyName, kFatFamilyName);
  XCTAssertTrue(profileData.hasImage);

  // If attempt to authenticate again, will reuse existing auth object.
  _completionCalled = NO;
  _keychainRemoved = NO;
  _keychainSaved = NO;
  _authError = nil;

  __block GIDGoogleUserCompletion completion;
  [[_user expect] refreshTokensIfNeededWithCompletion:SAVE_TO_ARG_BLOCK(completion)];

  XCTestExpectation *restorePreviousSignInExpectation =
      [self expectationWithDescription:@"Callback should be called"];

  [_signIn restorePreviousSignInWithCompletion:^(GIDGoogleUser * _Nullable user,
                                                 NSError * _Nullable error) {
    [restorePreviousSignInExpectation fulfill];
    XCTAssertNil(error, @"should have no error");
  }];

  completion(_user, nil);

  [self waitForExpectationsWithTimeout:1 handler:nil];
  XCTAssertFalse(_keychainRemoved, @"should not remove keychain");
  XCTAssertFalse(_keychainSaved, @"should not save to keychain again");

  if (restoredSignIn) {
    // Ignore the return value
    OCMVerify((void)[_keychainStore retrieveAuthSessionWithError:OCMArg.anyObjectRef]);
    OCMVerify([_keychainStore saveAuthSession:OCMOCK_ANY error:OCMArg.anyObjectRef]);
  }
}

#pragma mark - Private Helpers

- (NSDictionary<NSString *, NSString *> *)
    additionalParametersWithEMMPasscodeInfoRequired:(BOOL)emmPasscodeInfoRequired
                               claimsAsJSONRequired:(BOOL)claimsAsJSONRequired {
  NSMutableDictionary<NSString *, NSString *> *additionalParameters =
      [NSMutableDictionary dictionary];

  if (emmPasscodeInfoRequired) {
    additionalParameters[@"emm_passcode_info_required"] = @"1";
  }
  if (claimsAsJSONRequired) {
    additionalParameters[@"claims"] = kNonEssentialAuthTimeClaimJsonString;
  }

  return [additionalParameters copy];
}

@end
