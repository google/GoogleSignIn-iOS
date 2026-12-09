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

#import "GoogleSignIn/Sources/Public/GoogleSignIn/GIDGoogleUser.h"

#import <XCTest/XCTest.h>
#import <TargetConditionals.h>

#import "GoogleSignIn/Sources/Public/GoogleSignIn/GIDConfiguration.h"
#import "GoogleSignIn/Sources/Public/GoogleSignIn/GIDProfileData.h"
#import "GoogleSignIn/Sources/Public/GoogleSignIn/GIDSignIn.h"
#import "GoogleSignIn/Sources/Public/GoogleSignIn/GIDToken.h"

#import "GoogleSignIn/Sources/GIDAuthStateMigration/Fake/GIDFakeAuthStateMigration.h"
#import "GoogleSignIn/Sources/GIDGoogleUser_Private.h"
#import "GoogleSignIn/Sources/GIDSignInPreferences.h"
#import "GoogleSignIn/Sources/GIDSignIn_Private.h"
#import "GoogleSignIn/Tests/Unit/GIDFakeFetcherService.h"
#import "GoogleSignIn/Tests/Unit/GIDFakeMainBundle.h"
#import "GoogleSignIn/Tests/Unit/GIDGoogleUser+Testing.h"
#import "GoogleSignIn/Tests/Unit/GIDProfileData+Testing.h"
#import "GoogleSignIn/Tests/Unit/OIDAuthState+Testing.h"
#import "GoogleSignIn/Tests/Unit/OIDAuthorizationRequest+Testing.h"
#import "GoogleSignIn/Tests/Unit/OIDTokenRequest+Testing.h"
#import "GoogleSignIn/Tests/Unit/OIDTokenResponse+Testing.h"

@import GTMAppAuth;

#ifdef SWIFT_PACKAGE
@import AppAuth;
@import AppAuthTestHelpers;
@import GTMAppAuth;
@import GTMAppAuthTestHelpers;
#else
#import <AppAuth/OIDAuthState.h>
#import <AppAuth/OIDAuthorizationRequest.h>
#import <AppAuth/OIDAuthorizationResponse.h>
#import <AppAuth/OIDAuthorizationService.h>
#import <AppAuth/OIDError.h>
#import <AppAuth/OIDFakeAuthorizationService.h>
#import <AppAuth/OIDIDToken.h>
#import <AppAuth/OIDScopeUtilities.h>
#import <AppAuth/OIDTokenRequest.h>
#import <AppAuth/OIDTokenResponse.h>
#endif

// Observer that runs `onChange` and `onChangeWithDictionary` whenever an observed key path changes.
@interface GIDGoogleUserTestKVOObserver : NSObject

@property(nonatomic, copy, nullable) void (^onChange)(void);
@property(nonatomic, copy, nullable)
    void (^onChangeWithDictionary)(NSDictionary<NSKeyValueChangeKey, id> *_Nullable change);

@end

@implementation GIDGoogleUserTestKVOObserver

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey, id> *)change
                       context:(void *)context {
  if (self.onChange) {
    self.onChange();
  }
  if (self.onChangeWithDictionary) {
    self.onChangeWithDictionary(change);
  }
}

@end

static NSString *const kNewAccessToken = @"new_access_token";
static NSString *const kNewRefreshToken = @"new_refresh_token";

static NSTimeInterval const kTimeAccuracy = 10;
static NSTimeInterval const kIDTokenExpiresIn = 100;
static NSTimeInterval const kNewIDTokenExpiresIn = 200;

static NSString *const kNewScope = @"newScope";
static NSString *const kUserDefaultsSuiteName = @"GIDGoogleUserTestSuiteName";

@interface GIDGoogleUserTest : XCTestCase
@end

@implementation GIDGoogleUserTest {
  // Stands in for AppAuth; records the token requests the user makes.
  OIDFakeAuthorizationService *_authorizationService;
}

- (void)setUp {
  _authorizationService = [[OIDFakeAuthorizationService alloc] init];
}

- (void)tearDown {
  [[[NSUserDefaults alloc] initWithSuiteName:kUserDefaultsSuiteName]
      removePersistentDomainForName:kUserDefaultsSuiteName];
  [GIDSignInPreferences resetWrapperIdentifier];
}

#pragma mark - Tests

- (void)testInitWithAuthState {
  OIDAuthState *authState = [OIDAuthState testInstance];
  GIDGoogleUser *user = [[GIDGoogleUser alloc] initWithAuthState:authState
                                                     profileData:[GIDProfileData testInstance]];
  
  XCTAssertEqualObjects(user.grantedScopes, @[ OIDAuthorizationRequestTestingScope2 ]);
  XCTAssertEqualObjects(user.userID, kUserID);
  XCTAssertEqualObjects(user.configuration.hostedDomain, kHostedDomain);
  XCTAssertEqualObjects(user.configuration.clientID, OIDAuthorizationRequestTestingClientID);
  XCTAssertEqualObjects(user.profile, [GIDProfileData testInstance]);
  XCTAssertEqualObjects(user.accessToken.tokenString, kAccessToken);
  XCTAssertEqualObjects(user.refreshToken.tokenString, kRefreshToken);
  
  OIDIDToken *idToken = [[OIDIDToken alloc]
      initWithIDTokenString:authState.lastTokenResponse.idToken];
  XCTAssertEqualObjects(user.idToken.expirationDate, [idToken expiresAt]);
}

- (void)testCoding {
  if (@available(iOS 11, macOS 10.13, *)) {
    GIDGoogleUser *user = [[GIDGoogleUser alloc] initWithAuthState:[OIDAuthState testInstance]
                                                       profileData:[GIDProfileData testInstance]];
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:user
                                         requiringSecureCoding:YES
                                                         error:nil];
    GIDGoogleUser *newUser = [NSKeyedUnarchiver unarchivedObjectOfClass:[GIDGoogleUser class]
                                                               fromData:data
                                                                  error:nil];
    XCTAssertEqualObjects(user, newUser);
    XCTAssertTrue(GIDGoogleUser.supportsSecureCoding);
  }  else {
    XCTSkip(@"Required API is not available for this test.");
  }
}

#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
// Deprecated in iOS 13 and macOS 10.14
- (void)testLegacyCoding {
  GIDGoogleUser *user = [[GIDGoogleUser alloc] initWithAuthState:[OIDAuthState testInstance]
                                                     profileData:[GIDProfileData testInstance]];
  
  NSError *archiveError;
  NSData *data = [NSKeyedArchiver archivedDataWithRootObject:user
                                       requiringSecureCoding:NO
                                                       error:&archiveError];
  XCTAssertNil(archiveError);
  NSError *unarchiveError;
  GIDGoogleUser *newUser = [NSKeyedUnarchiver unarchivedObjectOfClass:[GIDGoogleUser class]
                                                             fromData:data
                                                                error:&unarchiveError];
  XCTAssertNil(unarchiveError);
  XCTAssertEqualObjects(user, newUser);
  XCTAssertTrue(GIDGoogleUser.supportsSecureCoding);
}
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST

// Test the old encoding format for backword compatability.
- (void)testOldFormatCoding {
  if (@available(iOS 11, macOS 10.13, *)) {
    OIDAuthState *authState = [OIDAuthState testInstance];
    GIDProfileData *profileDate = [GIDProfileData testInstance];
    GIDGoogleUserOldFormat *user = [[GIDGoogleUserOldFormat alloc] initWithAuthState:authState
                                                                         profileData:profileDate];
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:user
                                         requiringSecureCoding:YES
                                                         error:nil];
    GIDGoogleUser *newUser = [NSKeyedUnarchiver unarchivedObjectOfClass:[GIDGoogleUser class]
                                                               fromData:data
                                                                  error:nil];
    XCTAssertEqualObjects(user, newUser);
  }
}

- (void)testUpdateAuthState {
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:kAccessTokenExpiresIn
                                                idTokenExpiresIn:kIDTokenExpiresIn];
  
  NSString *updatedIDToken = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn];
  OIDAuthState *updatedAuthState = [OIDAuthState testInstanceWithIDToken:updatedIDToken
                                                             accessToken:kNewAccessToken
                                                    accessTokenExpiresIn:kAccessTokenExpiresIn
                                                            refreshToken:kNewRefreshToken];
  GIDProfileData *updatedProfileData = [GIDProfileData testInstance];
  
  [user updateWithTokenResponse:updatedAuthState.lastTokenResponse
          authorizationResponse:updatedAuthState.lastAuthorizationResponse
                    profileData:updatedProfileData];
  
  XCTAssertEqualObjects(user.accessToken.tokenString, kNewAccessToken);
  [self verifyUser:user accessTokenExpiresIn:kAccessTokenExpiresIn];
  
  XCTAssertEqualObjects(user.idToken.tokenString, updatedIDToken);
  [self verifyUser:user idTokenExpiresIn:kNewIDTokenExpiresIn];
  
  XCTAssertEqualObjects(user.refreshToken.tokenString, kNewRefreshToken);
  
  XCTAssertEqual(user.profile, updatedProfileData);
}

// When updating with a new OIDAuthState in which token information is not changed, the token objects
// should remain the same.
- (void)testUpdateAuthState_tokensAreNotChanged {
  NSString *idToken = [self idTokenWithExpiresIn:kIDTokenExpiresIn];
  OIDAuthState *authState = [OIDAuthState testInstanceWithIDToken:idToken
                                                      accessToken:kAccessToken
                                             accessTokenExpiresIn:kAccessTokenExpiresIn
                                                     refreshToken:kRefreshToken];
  
  GIDGoogleUser *user = [[GIDGoogleUser alloc] initWithAuthState:authState profileData:nil];
  
  GIDToken *accessTokenBeforeUpdate = user.accessToken;
  GIDToken *refreshTokenBeforeUpdate = user.refreshToken;
  GIDToken *idTokenBeforeUpdate = user.idToken;
  
  [user updateWithTokenResponse:authState.lastTokenResponse
          authorizationResponse:authState.lastAuthorizationResponse
                    profileData:nil];
  
  XCTAssertIdentical(user.accessToken, accessTokenBeforeUpdate);
  XCTAssertIdentical(user.idToken, idTokenBeforeUpdate);
  XCTAssertIdentical(user.refreshToken, refreshTokenBeforeUpdate);
}

- (void)testUpdateAuthState_publishesProfileWithTokens {
  NSString *idToken = [self idTokenWithExpiresIn:kIDTokenExpiresIn];
  OIDAuthState *authState = [OIDAuthState testInstanceWithIDToken:idToken
                                                      accessToken:kAccessToken
                                             accessTokenExpiresIn:kAccessTokenExpiresIn
                                                     refreshToken:kRefreshToken];

  GIDGoogleUser *user = [[GIDGoogleUser alloc] initWithAuthState:authState profileData:nil];

  GIDToken *accessTokenBeforeUpdate = user.accessToken;
  GIDToken *refreshTokenBeforeUpdate = user.refreshToken;
  GIDToken *idTokenBeforeUpdate = user.idToken;
  GIDProfileData *updatedProfileData = [GIDProfileData testInstance];

  [user updateWithTokenResponse:authState.lastTokenResponse
          authorizationResponse:authState.lastAuthorizationResponse
                    profileData:updatedProfileData];

  XCTAssertEqual(user.profile, updatedProfileData);
  XCTAssertIdentical(user.accessToken, accessTokenBeforeUpdate);
  XCTAssertIdentical(user.idToken, idTokenBeforeUpdate);
  XCTAssertIdentical(user.refreshToken, refreshTokenBeforeUpdate);
}

- (void)testUpdateAuthState_publishesGrantedScopesWithTokens {
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:kAccessTokenExpiresIn
                                                idTokenExpiresIn:kIDTokenExpiresIn];
  XCTAssertEqualObjects(user.grantedScopes, @[ OIDAuthorizationRequestTestingScope2 ]);

  NSArray<NSString *> *updatedScopes = @[ OIDAuthorizationRequestTestingScope2, kNewScope ];
  OIDAuthState *updatedAuthState = [self authStateWithGrantedScopes:updatedScopes
                                                        accessToken:kNewAccessToken];

  [user updateWithTokenResponse:updatedAuthState.lastTokenResponse
          authorizationResponse:updatedAuthState.lastAuthorizationResponse
                    profileData:nil];

  XCTAssertEqualObjects(user.grantedScopes, updatedScopes);
  XCTAssertEqualObjects(user.accessToken.tokenString, kNewAccessToken);
}

// The `scope` parameter is space-delimited (RFC 6749 section 3.3); surrounding whitespace and runs
// of spaces must not produce empty scopes.
- (void)testGrantedScopes_parsesSpaceDelimitedScopeString {
  NSString *scopeString = [NSString stringWithFormat:@"  %@   %@ ",
                                                     OIDAuthorizationRequestTestingScope,
                                                     OIDAuthorizationRequestTestingScope2];
  OIDAuthState *authState = [self authStateWithScopeString:scopeString
                                               accessToken:kAccessToken];

  GIDGoogleUser *user = [[GIDGoogleUser alloc] initWithAuthState:authState profileData:nil];

  NSArray<NSString *> *expectedScopes =
      @[ OIDAuthorizationRequestTestingScope, OIDAuthorizationRequestTestingScope2 ];
  XCTAssertEqualObjects(user.grantedScopes, expectedScopes);
}

// A token response without a `scope` parameter (RFC 6749 section 5.1) yields nil granted scopes.
- (void)testGrantedScopes_isNilWithoutScopeParameter {
  OIDAuthState *authState = [self authStateWithScopeString:nil accessToken:kAccessToken];

  GIDGoogleUser *user = [[GIDGoogleUser alloc] initWithAuthState:authState profileData:nil];

  XCTAssertNil(user.grantedScopes);
}

- (void)testConfiguration_isFixedAfterTokenUpdate {
  // The configuration is computed once at init and is fixed for the user's lifetime.
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:kAccessTokenExpiresIn
                                                idTokenExpiresIn:kIDTokenExpiresIn];
  GIDConfiguration *configurationBefore = user.configuration;

  NSString *updatedIDToken = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn];
  OIDAuthState *updatedAuthState = [OIDAuthState testInstanceWithIDToken:updatedIDToken
                                                             accessToken:kNewAccessToken
                                                    accessTokenExpiresIn:kAccessTokenExpiresIn
                                                            refreshToken:kNewRefreshToken];

  [user updateWithTokenResponse:updatedAuthState.lastTokenResponse
          authorizationResponse:updatedAuthState.lastAuthorizationResponse
                    profileData:nil];

  XCTAssertIdentical(user.configuration, configurationBefore);
  XCTAssertEqualObjects(user.configuration.clientID, OIDAuthorizationRequestTestingClientID);
  XCTAssertEqualObjects(user.configuration.hostedDomain, kHostedDomain);
}

- (void)testUpdateTokens_concurrentUpdates_leaveConsistentTokenSet {
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:kAccessTokenExpiresIn
                                                idTokenExpiresIn:kIDTokenExpiresIn];
  NSString *initialAccessToken = user.accessToken.tokenString;
  NSString *initialRefreshToken = user.refreshToken.tokenString;
  NSString *initialIDToken = user.idToken.tokenString;

  NSString *idTokenA = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn];
  NSString *accessTokenA = @"access_token_A";
  NSString *refreshTokenA = @"refresh_token_A";
  OIDAuthState *authStateA = [OIDAuthState testInstanceWithIDToken:idTokenA
                                                       accessToken:accessTokenA
                                              accessTokenExpiresIn:kAccessTokenExpiresIn
                                                      refreshToken:refreshTokenA];

  NSString *idTokenB = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn + 1];
  NSString *accessTokenB = @"access_token_B";
  NSString *refreshTokenB = @"refresh_token_B";
  OIDAuthState *authStateB = [OIDAuthState testInstanceWithIDToken:idTokenB
                                                       accessToken:accessTokenB
                                              accessTokenExpiresIn:kAccessTokenExpiresIn
                                                      refreshToken:refreshTokenB];

  XCTestExpectation *updateExpectation = [self expectationWithDescription:@"Updates finished"];
  XCTestExpectation *readExpectation = [self expectationWithDescription:@"Reads finished"];

  dispatch_queue_t updateQueue = dispatch_queue_create("com.google.gidgoogleuser.testUpdateTokens.update",
                                                       DISPATCH_QUEUE_CONCURRENT);
  dispatch_queue_t readQueue = dispatch_queue_create("com.google.gidgoogleuser.testUpdateTokens.read",
                                                     DISPATCH_QUEUE_CONCURRENT);

  NSInteger iterations = 200;

  // Concurrent updates
  dispatch_async(updateQueue, ^{
    dispatch_apply(iterations, updateQueue, ^(size_t i) {
      OIDAuthState *state = (i % 2 == 0) ? authStateA : authStateB;
      [user updateWithTokenResponse:state.lastTokenResponse
              authorizationResponse:state.lastAuthorizationResponse
                        profileData:nil];
    });
    [updateExpectation fulfill];
  });

  // Concurrent reads
  dispatch_async(readQueue, ^{
    dispatch_apply(iterations, readQueue, ^(size_t i) {
      GIDGoogleUserTokens *tokens = user.tokens;

      // Consistency check: the three tokens come from one snapshot read, so all three tokens
      // (access, refresh and ID) must come from the same state (initial, A, or B).
      if ([tokens.accessToken.tokenString isEqualToString:accessTokenA]) {
        XCTAssertEqualObjects(tokens.idToken.tokenString, idTokenA);
        XCTAssertEqualObjects(tokens.refreshToken.tokenString, refreshTokenA);
      } else if ([tokens.accessToken.tokenString isEqualToString:accessTokenB]) {
        XCTAssertEqualObjects(tokens.idToken.tokenString, idTokenB);
        XCTAssertEqualObjects(tokens.refreshToken.tokenString, refreshTokenB);
      } else {
        XCTAssertEqualObjects(tokens.accessToken.tokenString, initialAccessToken);
        XCTAssertEqualObjects(tokens.idToken.tokenString, initialIDToken);
        XCTAssertEqualObjects(tokens.refreshToken.tokenString, initialRefreshToken);
      }
    });
    [readExpectation fulfill];
  });

  [self waitForExpectationsWithTimeout:5 handler:nil];

  // Final state should be either A or B (whichever ran last)
  BOOL matchesA = [user.accessToken.tokenString isEqualToString:accessTokenA] &&
                  [user.refreshToken.tokenString isEqualToString:refreshTokenA] &&
                  [user.idToken.tokenString isEqualToString:idTokenA];
  BOOL matchesB = [user.accessToken.tokenString isEqualToString:accessTokenB] &&
                  [user.refreshToken.tokenString isEqualToString:refreshTokenB] &&
                  [user.idToken.tokenString isEqualToString:idTokenB];
  XCTAssertTrue(matchesA || matchesB);

  // This test is a reliable failure detector only under Thread Sanitizer.
  // The consistency assertion above is what gives it meaning without TSan.
}

// Races the `-didChangeState:` entry point (the one AppAuth calls when a token refresh updates the
// auth state) against snapshot reads. States A and B use different refresh tokens so a snapshot
// that mixes them fails.
- (void)testDidChangeState_concurrentUpdates_leaveConsistentTokenSet {
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:kAccessTokenExpiresIn
                                                idTokenExpiresIn:kIDTokenExpiresIn];
  NSString *initialAccessToken = user.accessToken.tokenString;
  NSString *initialRefreshToken = user.refreshToken.tokenString;
  NSString *initialIDToken = user.idToken.tokenString;

  NSString *idTokenA = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn];
  NSString *accessTokenA = @"access_token_A";
  NSString *refreshTokenA = @"refresh_token_A";
  OIDAuthState *authStateA = [OIDAuthState testInstanceWithIDToken:idTokenA
                                                       accessToken:accessTokenA
                                              accessTokenExpiresIn:kAccessTokenExpiresIn
                                                      refreshToken:refreshTokenA];

  NSString *idTokenB = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn + 1];
  NSString *accessTokenB = @"access_token_B";
  NSString *refreshTokenB = @"refresh_token_B";
  OIDAuthState *authStateB = [OIDAuthState testInstanceWithIDToken:idTokenB
                                                       accessToken:accessTokenB
                                              accessTokenExpiresIn:kAccessTokenExpiresIn
                                                      refreshToken:refreshTokenB];

  XCTestExpectation *updateExpectation = [self expectationWithDescription:@"Updates finished"];
  XCTestExpectation *readExpectation = [self expectationWithDescription:@"Reads finished"];

  dispatch_queue_t updateQueue =
      dispatch_queue_create("com.google.gidgoogleuser.testDidChangeState.update",
                            DISPATCH_QUEUE_CONCURRENT);
  dispatch_queue_t readQueue =
      dispatch_queue_create("com.google.gidgoogleuser.testDidChangeState.read",
                            DISPATCH_QUEUE_CONCURRENT);

  NSInteger iterations = 200;

  // Concurrent updates
  dispatch_async(updateQueue, ^{
    dispatch_apply(iterations, updateQueue, ^(size_t i) {
      OIDAuthState *state = (i % 2 == 0) ? authStateA : authStateB;
      [user didChangeState:state];
    });
    [updateExpectation fulfill];
  });

  // Concurrent reads
  dispatch_async(readQueue, ^{
    dispatch_apply(iterations, readQueue, ^(size_t i) {
      GIDGoogleUserTokens *tokens = user.tokens;

      // Consistency check: the three tokens come from one snapshot read, so all three tokens
      // (access, refresh and ID) must come from the same state (initial, A, or B).
      if ([tokens.accessToken.tokenString isEqualToString:accessTokenA]) {
        XCTAssertEqualObjects(tokens.idToken.tokenString, idTokenA);
        XCTAssertEqualObjects(tokens.refreshToken.tokenString, refreshTokenA);
      } else if ([tokens.accessToken.tokenString isEqualToString:accessTokenB]) {
        XCTAssertEqualObjects(tokens.idToken.tokenString, idTokenB);
        XCTAssertEqualObjects(tokens.refreshToken.tokenString, refreshTokenB);
      } else {
        XCTAssertEqualObjects(tokens.accessToken.tokenString, initialAccessToken);
        XCTAssertEqualObjects(tokens.idToken.tokenString, initialIDToken);
        XCTAssertEqualObjects(tokens.refreshToken.tokenString, initialRefreshToken);
      }
    });
    [readExpectation fulfill];
  });

  [self waitForExpectationsWithTimeout:5 handler:nil];

  // Final state should be either A or B (whichever ran last)
  BOOL matchesA = [user.accessToken.tokenString isEqualToString:accessTokenA] &&
                  [user.refreshToken.tokenString isEqualToString:refreshTokenA] &&
                  [user.idToken.tokenString isEqualToString:idTokenA];
  BOOL matchesB = [user.accessToken.tokenString isEqualToString:accessTokenB] &&
                  [user.refreshToken.tokenString isEqualToString:refreshTokenB] &&
                  [user.idToken.tokenString isEqualToString:idTokenB];
  XCTAssertTrue(matchesA || matchesB);

  // This test is a reliable failure detector only under Thread Sanitizer.
  // The consistency assertion above is what gives it meaning without TSan.
}

// Races concurrent token updates against plain reads of the three public token properties, which
// is how apps read them. Without Thread Sanitizer this only checks that nothing crashes; under
// Thread Sanitizer (`-enableThreadSanitizer YES`) it fails if any of the three properties is read
// without the lock that `-updateTokensWithAuthState:` writes them under.
- (void)testTokenProperties_concurrentUpdatesAndReads {
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:kAccessTokenExpiresIn
                                                idTokenExpiresIn:kIDTokenExpiresIn];

  NSString *idTokenA = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn];
  OIDAuthState *authStateA = [OIDAuthState testInstanceWithIDToken:idTokenA
                                                       accessToken:@"access_token_A"
                                              accessTokenExpiresIn:kAccessTokenExpiresIn
                                                      refreshToken:kNewRefreshToken];

  NSString *idTokenB = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn + 1];
  OIDAuthState *authStateB = [OIDAuthState testInstanceWithIDToken:idTokenB
                                                       accessToken:@"access_token_B"
                                              accessTokenExpiresIn:kAccessTokenExpiresIn
                                                      refreshToken:kNewRefreshToken];

  XCTestExpectation *updateExpectation = [self expectationWithDescription:@"Updates finished"];
  XCTestExpectation *readExpectation = [self expectationWithDescription:@"Reads finished"];

  dispatch_queue_t updateQueue =
      dispatch_queue_create("com.google.gidgoogleuser.testTokenProperties.update",
                            DISPATCH_QUEUE_CONCURRENT);
  dispatch_queue_t readQueue =
      dispatch_queue_create("com.google.gidgoogleuser.testTokenProperties.read",
                            DISPATCH_QUEUE_CONCURRENT);

  size_t iterations = 2000;

  dispatch_async(updateQueue, ^{
    dispatch_apply(iterations, updateQueue, ^(size_t i) {
      OIDAuthState *state = (i % 2 == 0) ? authStateA : authStateB;
      [user updateWithTokenResponse:state.lastTokenResponse
              authorizationResponse:state.lastAuthorizationResponse
                        profileData:nil];
    });
    [updateExpectation fulfill];
  });

  dispatch_async(readQueue, ^{
    dispatch_apply(iterations, readQueue, ^(size_t i) {
      (void)user.accessToken.tokenString;
      (void)user.refreshToken.tokenString;
      (void)user.idToken.tokenString;
    });
    [readExpectation fulfill];
  });

  [self waitForExpectationsWithTimeout:30 handler:nil];

  XCTAssertNotNil(user.accessToken);
}

// KVO observers of the token properties run while the user holds its auth state lock. This checks
// that an observer can call back into the user on the same thread, including starting another
// token update, without deadlocking or aborting.
- (void)testTokenObserver_reentersUserDuringUpdate {
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:kAccessTokenExpiresIn
                                                idTokenExpiresIn:kIDTokenExpiresIn];

  NSString *idTokenA = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn];
  OIDAuthState *authStateA = [OIDAuthState testInstanceWithIDToken:idTokenA
                                                       accessToken:@"access_token_A"
                                              accessTokenExpiresIn:kAccessTokenExpiresIn
                                                      refreshToken:kNewRefreshToken];

  NSString *idTokenB = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn + 1];
  OIDAuthState *authStateB = [OIDAuthState testInstanceWithIDToken:idTokenB
                                                       accessToken:@"access_token_B"
                                              accessTokenExpiresIn:kAccessTokenExpiresIn
                                                      refreshToken:kNewRefreshToken];

  NSString *accessTokenKeyPath = NSStringFromSelector(@selector(accessToken));
  GIDGoogleUserTestKVOObserver *observer = [[GIDGoogleUserTestKVOObserver alloc] init];
  __block NSInteger notificationCount = 0;
  __weak GIDGoogleUser *weakUser = user;

  observer.onChange = ^{
    notificationCount += 1;
    // Only the first notification re-enters, so the re-entrant update cannot recurse forever.
    if (notificationCount > 1) {
      return;
    }
    GIDGoogleUser *strongUser = weakUser;

    // These reads take the user's auth state lock again on this thread.
    (void)strongUser.grantedScopes;
    (void)strongUser.profile;
    XCTAssertNotNil(strongUser.configuration);

    // A re-entrant token update from inside the notification.
    [strongUser updateWithTokenResponse:authStateB.lastTokenResponse
                  authorizationResponse:authStateB.lastAuthorizationResponse
                            profileData:nil];
  };

  GIDGoogleUserTestKVOObserver *secondObserver = [[GIDGoogleUserTestKVOObserver alloc] init];
  NSMutableArray<NSString *> *observedTokenStrings = [NSMutableArray array];
  secondObserver.onChangeWithDictionary = ^(NSDictionary<NSKeyValueChangeKey, id> *change) {
    GIDToken *newToken = change[NSKeyValueChangeNewKey];
    if (newToken.tokenString) {
      [observedTokenStrings addObject:newToken.tokenString];
    }
  };

  [user addObserver:observer forKeyPath:accessTokenKeyPath options:0 context:NULL];
  [user addObserver:secondObserver
         forKeyPath:accessTokenKeyPath
            options:NSKeyValueObservingOptionNew
            context:NULL];

  [user updateWithTokenResponse:authStateA.lastTokenResponse
          authorizationResponse:authStateA.lastAuthorizationResponse
                    profileData:nil];

  [user removeObserver:observer forKeyPath:accessTokenKeyPath context:NULL];
  [user removeObserver:secondObserver forKeyPath:accessTokenKeyPath context:NULL];

  // Both the outer update and the re-entrant one notify, and the re-entrant one is applied last.
  XCTAssertGreaterThanOrEqual(notificationCount, 2);
  XCTAssertEqualObjects(user.accessToken.tokenString, @"access_token_B");
  // KVO may deliver the nested B notification to `secondObserver` before A's, so only the last
  // recorded value is asserted.
  XCTAssertGreaterThanOrEqual(observedTokenStrings.count, (NSUInteger)1);
  XCTAssertEqualObjects(observedTokenStrings.lastObject, @"access_token_B");
}

- (void)testProfile_notifiesKVOObserversOnUpdate {
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:kAccessTokenExpiresIn
                                                idTokenExpiresIn:kIDTokenExpiresIn];

  NSString *profileKeyPath = NSStringFromSelector(@selector(profile));
  GIDGoogleUserTestKVOObserver *observer = [[GIDGoogleUserTestKVOObserver alloc] init];
  __block NSInteger notificationCount = 0;
  observer.onChange = ^{
    notificationCount += 1;
  };

  [user addObserver:observer forKeyPath:profileKeyPath options:0 context:NULL];

  OIDAuthState *authState = [OIDAuthState testInstance];
  [user updateWithTokenResponse:authState.lastTokenResponse
          authorizationResponse:authState.lastAuthorizationResponse
                    profileData:[GIDProfileData testInstance]];

  [user removeObserver:observer forKeyPath:profileKeyPath context:NULL];

  XCTAssertGreaterThanOrEqual(notificationCount, 1);
}

- (void)testFetcherAuthorizer {
  // This is really hard to test without assuming how GTMAppAuthFetcherAuthorization works
  // internally, so let's just take the shortcut here by asserting we get a
  // GTMAppAuthFetcherAuthorization object.
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:kAccessTokenExpiresIn
                                                idTokenExpiresIn:kIDTokenExpiresIn];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  id<GTMFetcherAuthorizationProtocol> fetcherAuthorizer = user.fetcherAuthorizer;
#pragma clang diagnostic pop
  XCTAssertTrue([fetcherAuthorizer isKindOfClass:[GTMAuthSession class]]);
  XCTAssertTrue([fetcherAuthorizer canAuthorize]);
}

- (void)testFetcherAuthorizer_returnTheSameInstance {
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:kAccessTokenExpiresIn
                                                idTokenExpiresIn:kIDTokenExpiresIn];
  
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  id<GTMFetcherAuthorizationProtocol> fetcherAuthorizer = user.fetcherAuthorizer;
  id<GTMFetcherAuthorizationProtocol> fetcherAuthorizer2 = user.fetcherAuthorizer;
#pragma clang diagnostic pop

  XCTAssertIdentical(fetcherAuthorizer, fetcherAuthorizer2);
}

#pragma mark - Test `refreshTokensIfNeededWithCompletion:`

- (void)testRefreshTokensIfNeededWithCompletion_refresh_givenBothTokensExpired {
  // Both tokens expired 10 seconds ago.
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:-10 idTokenExpiresIn:-10];
  NSString *newIdToken = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn];
  
  XCTestExpectation *expectation = [self expectationWithDescription:@"Callback is called"];
  
  // Save the intermediate states.
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser * _Nullable user,
                                              NSError * _Nullable error) {
    [expectation fulfill];
    XCTAssertNil(error);
    XCTAssertEqualObjects(user.accessToken.tokenString, kNewAccessToken);
    [self verifyUser:user accessTokenExpiresIn:kAccessTokenExpiresIn];
    XCTAssertEqualObjects(user.idToken.tokenString, newIdToken);
    [self verifyUser:user idTokenExpiresIn:kNewIDTokenExpiresIn];
  }];
  
  // Creates a fake response.
  OIDTokenResponse *fakeResponse = [OIDTokenResponse testInstanceWithIDToken:newIdToken
                                                                 accessToken:kNewAccessToken
                                                                   expiresIn:@(kAccessTokenExpiresIn)
                                                                refreshToken:kRefreshToken
                                                                tokenRequest:nil];
  
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  _authorizationService.lastTokenCallback(fakeResponse, nil);
  [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testRefreshTokens_refresh_givenBothTokensExpired_NoNewIDToken {
  // Both tokens expired 10 seconds ago.
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:-10 idTokenExpiresIn:-10];
  // Creates a fake response without ID token.
  
  OIDTokenResponse *fakeResponse = [OIDTokenResponse testInstanceWithIDToken:nil
                                                                 accessToken:kNewAccessToken
                                                                   expiresIn:@(kAccessTokenExpiresIn)
                                                                refreshToken:kRefreshToken
                                                                tokenRequest:nil];
  
  XCTestExpectation *expectation = [self expectationWithDescription:@"Callback is called"];
  
  // Save the intermediate states.
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser * _Nullable user,
                                              NSError * _Nullable error) {
    [expectation fulfill];
    XCTAssertNil(error);
    XCTAssertEqualObjects(user.accessToken.tokenString, kNewAccessToken);
    [self verifyUser:user accessTokenExpiresIn:kAccessTokenExpiresIn];
    XCTAssertNil(user.idToken);
  }];
  
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  _authorizationService.lastTokenCallback(fakeResponse, nil);
  [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testRefreshTokensIfNeededWithCompletion_refresh_givenAccessTokenExpired {
  // Access token expired 10 seconds ago. ID token will expire in 10 minutes.
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:-10 idTokenExpiresIn:10 * 60];
  // Creates a fake response.
  NSString *newIdToken = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn];
  OIDTokenResponse *fakeResponse = [OIDTokenResponse testInstanceWithIDToken:newIdToken
                                                                 accessToken:kNewAccessToken
                                                                   expiresIn:@(kAccessTokenExpiresIn)
                                                                refreshToken:kRefreshToken
                                                                tokenRequest:nil];
  
  XCTestExpectation *expectation = [self expectationWithDescription:@"Callback is called"];
  
  // Save the intermediate states.
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser * _Nullable user,
                                              NSError * _Nullable error) {
    [expectation fulfill];
    XCTAssertNil(error);
    XCTAssertEqualObjects(user.accessToken.tokenString, kNewAccessToken);
    [self verifyUser:user accessTokenExpiresIn:kAccessTokenExpiresIn];
    XCTAssertEqualObjects(user.idToken.tokenString, newIdToken);
    [self verifyUser:user idTokenExpiresIn:kNewIDTokenExpiresIn];
  }];
  
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  _authorizationService.lastTokenCallback(fakeResponse, nil);
  [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testRefreshTokensIfNeededWithCompletion_refresh_givenIDTokenExpired {
  // ID token expired 10 seconds ago. Access token will expire in 10 minutes.
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:10 * 60 idTokenExpiresIn:-10];
  
  // Creates a fake response.
  NSString *newIdToken = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn];
  OIDTokenResponse *fakeResponse = [OIDTokenResponse testInstanceWithIDToken:newIdToken
                                                                 accessToken:kNewAccessToken
                                                                   expiresIn:@(kAccessTokenExpiresIn)
                                                                refreshToken:kRefreshToken
                                                                tokenRequest:nil];
  
  XCTestExpectation *expectation = [self expectationWithDescription:@"Callback is called"];
  
  // Save the intermediate states.
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser * _Nullable user,
                                              NSError * _Nullable error) {
    [expectation fulfill];
    XCTAssertNil(error);
    XCTAssertEqualObjects(user.accessToken.tokenString, kNewAccessToken);
    [self verifyUser:user accessTokenExpiresIn:kAccessTokenExpiresIn];
    
    XCTAssertEqualObjects(user.idToken.tokenString, newIdToken);
    [self verifyUser:user idTokenExpiresIn:kNewIDTokenExpiresIn];
  }];
  
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  _authorizationService.lastTokenCallback(fakeResponse, nil);
  [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testRefreshTokensIfNeededWithCompletion_noRefresh_givenBothTokensNotExpired {
  // Both tokens will expire in 10 min.
  NSTimeInterval expiresIn = 10 * 60;
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:expiresIn
                                                idTokenExpiresIn:expiresIn];
  
  NSString *accessTokenStringBeforeRefresh = user.accessToken.tokenString;
  NSString *idTokenStringBeforeRefresh = user.idToken.tokenString;
  
  XCTestExpectation *expectation = [self expectationWithDescription:@"Callback is called"];
  
  // Save the intermediate states.
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser * _Nullable user,
                                              NSError * _Nullable error) {
    [expectation fulfill];
    XCTAssertNil(error);
  }];
  
  [self waitForExpectationsWithTimeout:1 handler:nil];
  
  XCTAssertEqual(_authorizationService.tokenRequestCount, 0u);
  XCTAssertEqualObjects(user.accessToken.tokenString, accessTokenStringBeforeRefresh);
  [self verifyUser:user accessTokenExpiresIn:expiresIn];
  XCTAssertEqualObjects(user.idToken.tokenString, idTokenStringBeforeRefresh);
  [self verifyUser:user idTokenExpiresIn:expiresIn];
}

- (void)testRefreshTokensIfNeededWithCompletion_noRefresh_givenRefreshErrors {
  // Both tokens expired 10 second ago.
  NSTimeInterval expiresIn = -10;
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:expiresIn
                                                idTokenExpiresIn:expiresIn];
  
  NSString *accessTokenStringBeforeRefresh = user.accessToken.tokenString;
  NSString *idTokenStringBeforeRefresh = user.idToken.tokenString;
  
  XCTestExpectation *expectation = [self expectationWithDescription:@"Callback is called"];
  
  // Save the intermediate states.
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser * _Nullable user,
                                              NSError * _Nullable error) {
    [expectation fulfill];
    XCTAssertNotNil(error);
    XCTAssertNil(user);
  }];
  
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  _authorizationService.lastTokenCallback(nil, [self fakeError]);
  [self waitForExpectationsWithTimeout:1 handler:nil];
  
  XCTAssertEqualObjects(user.accessToken.tokenString, accessTokenStringBeforeRefresh);
  [self verifyUser:user accessTokenExpiresIn:expiresIn];
  XCTAssertEqualObjects(user.idToken.tokenString, idTokenStringBeforeRefresh);
  [self verifyUser:user idTokenExpiresIn:expiresIn];
}

- (void)testRefreshTokensIfNeededWithCompletion_handleConcurrentRefresh {
  // Both tokens expired 10 second ago.
  NSTimeInterval expiresIn = -10;
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:expiresIn
                                                idTokenExpiresIn:expiresIn];
  // Creates a fake response.
  NSString *newIdToken = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn];
  OIDTokenResponse *fakeResponse = [OIDTokenResponse testInstanceWithIDToken:newIdToken
                                                                 accessToken:kNewAccessToken
                                                                   expiresIn:@(kAccessTokenExpiresIn)
                                                                refreshToken:kRefreshToken
                                                                tokenRequest:nil];
  
  XCTestExpectation *firstExpectation =
      [self expectationWithDescription:@"First callback is called"];
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser *user, NSError *error) {
    [firstExpectation fulfill];
    XCTAssertNil(error);
    
    XCTAssertEqualObjects(user.accessToken.tokenString, kNewAccessToken);
    [self verifyUser:user accessTokenExpiresIn:kAccessTokenExpiresIn];
    
    XCTAssertEqualObjects(user.idToken.tokenString, newIdToken);
    [self verifyUser:user idTokenExpiresIn:kNewIDTokenExpiresIn];
  }];
  XCTestExpectation *secondExpectation =
      [self expectationWithDescription:@"Second callback is called"];
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser *user, NSError *error) {
    [secondExpectation fulfill];
    XCTAssertNil(error);
    
    XCTAssertEqualObjects(user.accessToken.tokenString, kNewAccessToken);
    [self verifyUser:user accessTokenExpiresIn:kAccessTokenExpiresIn];
    
    XCTAssertEqualObjects(user.idToken.tokenString, newIdToken);
    [self verifyUser:user idTokenExpiresIn:kNewIDTokenExpiresIn];
  }];
  
  XCTAssertEqual(_authorizationService.tokenRequestCount, 1u);
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  _authorizationService.lastTokenCallback(fakeResponse, nil);
  [self waitForExpectationsWithTimeout:1 handler:nil];
}

// Races the token refresh callback (the response AppAuth delivers for a request made by
// -refreshTokensIfNeededWithCompletion:) against -updateWithTokenResponse:authorizationResponse:
// profileData: and snapshot reads. The callback applies state C; the sign-in updates apply states
// A and B. All three updates take `_authStateLock`, so every snapshot must come from one state.
- (void)testRefreshTokensIfNeeded_concurrentSignInUpdates_leaveConsistentTokenSet {
  // The access token expired 10 seconds ago, so the refresh performs a fetch.
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:-10
                                                idTokenExpiresIn:kIDTokenExpiresIn];
  NSString *initialAccessToken = user.accessToken.tokenString;
  NSString *initialRefreshToken = user.refreshToken.tokenString;
  NSString *initialIDToken = user.idToken.tokenString;

  NSString *idTokenA = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn];
  NSString *accessTokenA = @"access_token_A";
  NSString *refreshTokenA = @"refresh_token_A";
  OIDAuthState *authStateA = [OIDAuthState testInstanceWithIDToken:idTokenA
                                                       accessToken:accessTokenA
                                              accessTokenExpiresIn:kAccessTokenExpiresIn
                                                      refreshToken:refreshTokenA];

  NSString *idTokenB = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn + 1];
  NSString *accessTokenB = @"access_token_B";
  NSString *refreshTokenB = @"refresh_token_B";
  OIDAuthState *authStateB = [OIDAuthState testInstanceWithIDToken:idTokenB
                                                       accessToken:accessTokenB
                                              accessTokenExpiresIn:kAccessTokenExpiresIn
                                                      refreshToken:refreshTokenB];

  NSString *idTokenC = [self idTokenWithExpiresIn:kNewIDTokenExpiresIn + 2];
  NSString *accessTokenC = @"access_token_C";
  NSString *refreshTokenC = @"refresh_token_C";
  OIDTokenResponse *refreshResponse =
      [OIDTokenResponse testInstanceWithIDToken:idTokenC
                                    accessToken:accessTokenC
                                      expiresIn:@(kAccessTokenExpiresIn)
                                   refreshToken:refreshTokenC
                                   tokenRequest:nil];

  XCTestExpectation *completionExpectation =
      [self expectationWithDescription:@"Refresh completion is called"];
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser *_Nullable refreshedUser,
                                              NSError *_Nullable error) {
    [completionExpectation fulfill];
  }];
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  OIDTokenCallback tokenFetchHandler = _authorizationService.lastTokenCallback;

  XCTestExpectation *refreshExpectation = [self expectationWithDescription:@"Refreshes finished"];
  XCTestExpectation *updateExpectation = [self expectationWithDescription:@"Updates finished"];
  XCTestExpectation *readExpectation = [self expectationWithDescription:@"Reads finished"];

  dispatch_queue_t refreshQueue =
      dispatch_queue_create("com.google.gidgoogleuser.testRefreshTokensIfNeeded.refresh",
                            DISPATCH_QUEUE_CONCURRENT);
  dispatch_queue_t updateQueue =
      dispatch_queue_create("com.google.gidgoogleuser.testRefreshTokensIfNeeded.update",
                            DISPATCH_QUEUE_CONCURRENT);
  dispatch_queue_t readQueue =
      dispatch_queue_create("com.google.gidgoogleuser.testRefreshTokensIfNeeded.read",
                            DISPATCH_QUEUE_CONCURRENT);

  NSInteger iterations = 200;

  // Concurrent refresh responses. Delivering the same response repeatedly is harmless: the first
  // delivery drains the completion queue and the rest only update the auth state again.
  dispatch_async(refreshQueue, ^{
    dispatch_apply(iterations, refreshQueue, ^(size_t i) {
      tokenFetchHandler(refreshResponse, nil);
    });
    [refreshExpectation fulfill];
  });

  // Concurrent sign-in updates
  dispatch_async(updateQueue, ^{
    dispatch_apply(iterations, updateQueue, ^(size_t i) {
      OIDAuthState *state = (i % 2 == 0) ? authStateA : authStateB;
      [user updateWithTokenResponse:state.lastTokenResponse
              authorizationResponse:state.lastAuthorizationResponse
                        profileData:nil];
    });
    [updateExpectation fulfill];
  });

  // Concurrent reads
  dispatch_async(readQueue, ^{
    dispatch_apply(iterations, readQueue, ^(size_t i) {
      GIDGoogleUserTokens *tokens = user.tokens;

      // Consistency check: the three tokens come from one snapshot read, so all three tokens
      // (access, refresh and ID) must come from the same state (initial, A, B, or C).
      if ([tokens.accessToken.tokenString isEqualToString:accessTokenA]) {
        XCTAssertEqualObjects(tokens.idToken.tokenString, idTokenA);
        XCTAssertEqualObjects(tokens.refreshToken.tokenString, refreshTokenA);
      } else if ([tokens.accessToken.tokenString isEqualToString:accessTokenB]) {
        XCTAssertEqualObjects(tokens.idToken.tokenString, idTokenB);
        XCTAssertEqualObjects(tokens.refreshToken.tokenString, refreshTokenB);
      } else if ([tokens.accessToken.tokenString isEqualToString:accessTokenC]) {
        XCTAssertEqualObjects(tokens.idToken.tokenString, idTokenC);
        XCTAssertEqualObjects(tokens.refreshToken.tokenString, refreshTokenC);
      } else {
        XCTAssertEqualObjects(tokens.accessToken.tokenString, initialAccessToken);
        XCTAssertEqualObjects(tokens.idToken.tokenString, initialIDToken);
        XCTAssertEqualObjects(tokens.refreshToken.tokenString, initialRefreshToken);
      }
    });
    [readExpectation fulfill];
  });

  [self waitForExpectationsWithTimeout:5 handler:nil];

  // Final state should be A, B or C (whichever update ran last)
  BOOL matchesA = [user.accessToken.tokenString isEqualToString:accessTokenA] &&
                  [user.refreshToken.tokenString isEqualToString:refreshTokenA] &&
                  [user.idToken.tokenString isEqualToString:idTokenA];
  BOOL matchesB = [user.accessToken.tokenString isEqualToString:accessTokenB] &&
                  [user.refreshToken.tokenString isEqualToString:refreshTokenB] &&
                  [user.idToken.tokenString isEqualToString:idTokenB];
  BOOL matchesC = [user.accessToken.tokenString isEqualToString:accessTokenC] &&
                  [user.refreshToken.tokenString isEqualToString:refreshTokenC] &&
                  [user.idToken.tokenString isEqualToString:idTokenC];
  XCTAssertTrue(matchesA || matchesB || matchesC);

  // This test is a reliable failure detector only under Thread Sanitizer.
  // The consistency assertion above is what gives it meaning without TSan.
}

- (void)testRefreshTokensIfNeededWithCompletion_noRefresh_givenRefreshTokenExpired {
  NSTimeInterval expiresIn = -10;
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:expiresIn
                                                idTokenExpiresIn:expiresIn
                                           refreshTokenExpiresIn:expiresIn];
    
  XCTestExpectation *expectation = [self expectationWithDescription:@"Callback is called"];
    
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser * _Nullable user,
                                              NSError * _Nullable error) {
    [expectation fulfill];
    XCTAssertNil(user);
    XCTAssertEqualObjects(error.domain, kGIDSignInErrorDomain);
    XCTAssertEqual(error.code, kGIDSignInErrorCodeRefreshTokenExpired);
  }];
    
  [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testRefreshTokensIfNeeded_dropsResponseForReplacedAuthorization {
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:-10
                                                idTokenExpiresIn:kIDTokenExpiresIn];
  XCTAssertEqualObjects(user.grantedScopes, @[ OIDAuthorizationRequestTestingScope2 ]);

  XCTestExpectation *expectation = [self expectationWithDescription:@"Callback is called"];
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser *_Nullable refreshedUser,
                                              NSError *_Nullable error) {
    [expectation fulfill];
    XCTAssertNotNil(refreshedUser);
    XCTAssertNil(error);
  }];

  // The add-scopes flow replaces the authorization while the refresh is in flight.
  NSArray<NSString *> *scopesAfterAddScopes = @[ OIDAuthorizationRequestTestingScope2, kNewScope ];
  OIDAuthState *updatedAuthState =
      [self authStateWithGrantedScopes:scopesAfterAddScopes
                           accessToken:@"access_token_after_add_scopes"];
  [user updateWithTokenResponse:updatedAuthState.lastTokenResponse
          authorizationResponse:updatedAuthState.lastAuthorizationResponse
                    profileData:nil];

  // The stale response carries the old grant's scope and a different access token.
  OIDTokenResponse *staleResponse =
      [OIDTokenResponse testInstanceWithIDToken:[self idTokenWithExpiresIn:kNewIDTokenExpiresIn]
                                    accessToken:kNewAccessToken
                                      expiresIn:@(kAccessTokenExpiresIn)
                                   refreshToken:kRefreshToken
                                   tokenRequest:nil];
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  _authorizationService.lastTokenCallback(staleResponse, nil);
  [self waitForExpectationsWithTimeout:1 handler:nil];

  XCTAssertEqualObjects(user.accessToken.tokenString, @"access_token_after_add_scopes");
  XCTAssertEqualObjects(user.grantedScopes, scopesAfterAddScopes);
}

- (void)testRefreshTokensIfNeeded_dropsErrorForReplacedAuthorization {
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:-10
                                                idTokenExpiresIn:kIDTokenExpiresIn];

  XCTestExpectation *expectation = [self expectationWithDescription:@"Callback is called"];
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser *_Nullable refreshedUser,
                                              NSError *_Nullable error) {
    [expectation fulfill];
    XCTAssertNotNil(refreshedUser);
    XCTAssertNil(error);
  }];

  // The add-scopes flow replaces the authorization while the refresh is in flight.
  OIDAuthState *updatedAuthState =
      [self authStateWithGrantedScopes:@[ OIDAuthorizationRequestTestingScope2, kNewScope ]
                           accessToken:@"access_token_after_add_scopes"];
  [user updateWithTokenResponse:updatedAuthState.lastTokenResponse
          authorizationResponse:updatedAuthState.lastAuthorizationResponse
                    profileData:nil];

  // A stale OAuth token error for the old grant must not invalidate the new authorization.
  NSError *staleError = [NSError errorWithDomain:OIDOAuthTokenErrorDomain
                                            code:OIDErrorCodeOAuthTokenInvalidGrant
                                        userInfo:nil];
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  _authorizationService.lastTokenCallback(nil, staleError);
  [self waitForExpectationsWithTimeout:1 handler:nil];

  XCTAssertTrue(user.authState.isAuthorized);
  XCTAssertNil(user.authState.authorizationError);
  XCTAssertEqualObjects(user.accessToken.tokenString, @"access_token_after_add_scopes");
}

- (void)testWrapperIdentifier_PresentOnRefreshRequestWhenSet {
  GIDSignIn.wrapperIdentifier = @"firebase";

  // Both tokens expired 10 seconds ago.
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:-10 idTokenExpiresIn:-10];

  XCTestExpectation *expectation = [self expectationWithDescription:
      @"refreshTokensIfNeededWithCompletion returns with wrapper identifier set"];

  // Save the intermediate states.
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser * _Nullable user,
                                              NSError * _Nullable error) {
    [expectation fulfill];
  }];

  XCTAssertEqualObjects(_authorizationService.lastTokenRequest.additionalParameters[@"gidwrapper"],
                        @"firebase");

  // Clean up the handler by providing a fake response to fulfill any internal state.
  OIDTokenResponse *fakeResponse =
      [OIDTokenResponse testInstanceWithIDToken:nil
                                    accessToken:kNewAccessToken
                                      expiresIn:@(kAccessTokenExpiresIn)
                                   refreshToken:kRefreshToken
                                   tokenRequest:_authorizationService.lastTokenRequest];
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  _authorizationService.lastTokenCallback(fakeResponse, nil);
  [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testWrapperIdentifier_AbsentOnRefreshRequestWhenUnset {
  [GIDSignInPreferences resetWrapperIdentifier];

  // Both tokens expired 10 seconds ago.
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:-10 idTokenExpiresIn:-10];

  XCTestExpectation *expectation = [self expectationWithDescription:
      @"refreshTokensIfNeededWithCompletion returns with wrapper identifier unset"];

  // Save the intermediate states.
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser * _Nullable user,
                                              NSError * _Nullable error) {
    [expectation fulfill];
  }];

  XCTAssertNil(_authorizationService.lastTokenRequest.additionalParameters[@"gidwrapper"]);

  // Clean up the handler by providing a fake response.
  OIDTokenResponse *fakeResponse =
      [OIDTokenResponse testInstanceWithIDToken:nil
                                    accessToken:kNewAccessToken
                                      expiresIn:@(kAccessTokenExpiresIn)
                                   refreshToken:kRefreshToken
                                   tokenRequest:_authorizationService.lastTokenRequest];
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  _authorizationService.lastTokenCallback(fakeResponse, nil);
  [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testWrapperIdentifier_AbsentOnRefreshRequestWhenDropped {
  // Assert that attempting to set a dropped identifier is ignored.
  XCTAssertNoThrow(GIDSignIn.wrapperIdentifier = @"firebasé");

  // The rejection leaves the store nil.
  XCTAssertNil(GIDSignIn.wrapperIdentifier);

  // Both tokens expired 10 seconds ago.
  GIDGoogleUser *user = [self googleUserWithAccessTokenExpiresIn:-10 idTokenExpiresIn:-10];

  XCTestExpectation *expectation = [self expectationWithDescription:
      @"refreshTokensIfNeededWithCompletion returns with wrapper identifier dropped"];

  // Save the intermediate states.
  [user refreshTokensIfNeededWithCompletion:^(GIDGoogleUser * _Nullable user,
                                              NSError * _Nullable error) {
    [expectation fulfill];
  }];

  // Assert the captured token request additionalParameters does NOT contain key @"gidwrapper".
  XCTAssertNil(_authorizationService.lastTokenRequest.additionalParameters[@"gidwrapper"]);

  // Assert it DOES contain kSDKVersionLoggingParameter and kEnvironmentLoggingParameter.
  XCTAssertEqualObjects(
      _authorizationService.lastTokenRequest.additionalParameters[kSDKVersionLoggingParameter],
      [GIDSignInPreferences sdkVersion]);
  XCTAssertEqualObjects(
      _authorizationService.lastTokenRequest.additionalParameters[kEnvironmentLoggingParameter],
      [GIDSignInPreferences environment]);

  // Clean up the handler by providing a fake response.
  OIDTokenResponse *fakeResponse =
      [OIDTokenResponse testInstanceWithIDToken:nil
                                    accessToken:kNewAccessToken
                                      expiresIn:@(kAccessTokenExpiresIn)
                                   refreshToken:kRefreshToken
                                   tokenRequest:_authorizationService.lastTokenRequest];
  XCTAssertNotNil(_authorizationService.lastTokenCallback);
  _authorizationService.lastTokenCallback(fakeResponse, nil);
  [self waitForExpectationsWithTimeout:1 handler:nil];
}

# pragma mark - Test `addScopes:`

- (void)testAddScopes_success {
  GIDSignIn *signIn = [self signInWithFakes];
  GIDGoogleUser *user = [self googleUserOwnedBySignIn:signIn];
  signIn.currentUser = user;

  [user addScopes:@[kNewScope]
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
      presentingViewController:[[UIViewController alloc] init]
#elif TARGET_OS_OSX
              presentingWindow:[[NSWindow alloc] init]
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
                    completion:nil];

  XCTAssertNotNil(_authorizationService.lastAuthorizationRequest);
  NSSet<NSString *> *requestedScopes = [NSSet setWithArray:
      [_authorizationService.lastAuthorizationRequest.scope componentsSeparatedByString:@" "]];
  NSSet<NSString *> *expectedScopes =
      [NSSet setWithObjects:kNewScope, OIDAuthorizationRequestTestingScope2, nil];
  XCTAssertEqualObjects(requestedScopes, expectedScopes);
}

- (void)testAddScopes_failure_addScopesToPreviousUser {
  GIDSignIn *signIn = [self signInWithFakes];
  signIn.currentUser = [self googleUserOwnedBySignIn:signIn];
  GIDGoogleUser *previousUser = [self googleUserOwnedBySignIn:signIn];

  XCTestExpectation *expectation =
      [self expectationWithDescription:@"Completion is called."];

  [previousUser addScopes:@[kNewScope]
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
      presentingViewController:[[UIViewController alloc] init]
#elif TARGET_OS_OSX
              presentingWindow:[[NSWindow alloc] init]
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
                    completion:^(GIDSignInResult *signInResult, NSError *error) {
    [expectation fulfill];
    XCTAssertNil(signInResult);
    XCTAssertEqual(error.code, kGIDSignInErrorCodeMismatchWithCurrentUser);
  }];

  [self waitForExpectationsWithTimeout:1 handler:nil];
  XCTAssertNil(_authorizationService.lastAuthorizationRequest);
}

- (void)testAddScopes_failure_addScopesToPreviousUser_currentUserIsNull {
  GIDSignIn *signIn = [self signInWithFakes];
  signIn.currentUser = nil;
  GIDGoogleUser *previousUser = [self googleUserOwnedBySignIn:signIn];

  XCTestExpectation *expectation =
      [self expectationWithDescription:@"Completion is called."];

  [previousUser addScopes:@[kNewScope]
#if TARGET_OS_IOS || TARGET_OS_MACCATALYST
      presentingViewController:[[UIViewController alloc] init]
#elif TARGET_OS_OSX
              presentingWindow:[[NSWindow alloc] init]
#endif // TARGET_OS_IOS || TARGET_OS_MACCATALYST
                    completion:^(GIDSignInResult *signInResult, NSError *error) {
    [expectation fulfill];
    XCTAssertNil(signInResult);
    XCTAssertEqual(error.code, kGIDSignInErrorCodeMismatchWithCurrentUser);
  }];

  [self waitForExpectationsWithTimeout:1 handler:nil];
  XCTAssertNil(_authorizationService.lastAuthorizationRequest);
}

#pragma mark - Helpers

// Returns a GIDSignIn wired to the fake authorization service, store, fetcher, migration and
// bundle, with isolated user defaults.
- (GIDSignIn *)signInWithFakes {
  GIDFakeMainBundle *fakeMainBundle =
      [[GIDFakeMainBundle alloc] initWithClientID:OIDAuthorizationRequestTestingClientID];
  [fakeMainBundle fakeAllSchemesSupported];

  NSUserDefaults *userDefaults = [[NSUserDefaults alloc] initWithSuiteName:kUserDefaultsSuiteName];
  [userDefaults removePersistentDomainForName:kUserDefaultsSuiteName];
  [userDefaults setBool:YES forKey:kAppHasRunBeforeKey];

  return [[GIDSignIn alloc] initWithKeychainStore:[[GTMAuthSessionStoreFake alloc] init]
                        authStateMigrationService:[[GIDFakeAuthStateMigration alloc] init]
                                           bundle:fakeMainBundle
                                     userDefaults:userDefaults
                             authorizationService:_authorizationService
                                   fetcherService:[[GIDFakeFetcherService alloc] init]];
}

// Returns a user whose owning sign-in instance is `signIn`.
- (GIDGoogleUser *)googleUserOwnedBySignIn:(GIDSignIn *)signIn {
  return [[GIDGoogleUser alloc] initWithAuthState:[OIDAuthState testInstance]
                                      profileData:nil
                             authorizationService:_authorizationService
                                           signIn:signIn];
}

// Returns a GIDGoogleUser with different tokens expiresIn time. The token strings are constants.
- (GIDGoogleUser *)googleUserWithAccessTokenExpiresIn:(NSTimeInterval)accessTokenExpiresIn
                                     idTokenExpiresIn:(NSTimeInterval)idTokenExpiresIn {
  NSString *idToken = [self idTokenWithExpiresIn:idTokenExpiresIn];
  OIDAuthState *authState = [OIDAuthState testInstanceWithIDToken:idToken
                                                      accessToken:kAccessToken
                                             accessTokenExpiresIn:accessTokenExpiresIn
                                                     refreshToken:kRefreshToken];
  
  return [[GIDGoogleUser alloc] initWithAuthState:authState
                                      profileData:nil
                             authorizationService:_authorizationService];
}

- (GIDGoogleUser *)googleUserWithAccessTokenExpiresIn:(NSTimeInterval)accessTokenExpiresIn
                                     idTokenExpiresIn:(NSTimeInterval)idTokenExpiresIn
                                refreshTokenExpiresIn:(NSTimeInterval)refreshTokenExpiresIn {
  NSString *idToken = [self idTokenWithExpiresIn:idTokenExpiresIn];

  OIDAuthState *authState = [OIDAuthState testInstanceWithIDToken:idToken
                                                      accessToken:kAccessToken
                                             accessTokenExpiresIn:accessTokenExpiresIn
                                                     refreshToken:kRefreshToken
                                            refreshTokenExpiresIn:refreshTokenExpiresIn];
  
  return [[GIDGoogleUser alloc] initWithAuthState:authState
                                      profileData:nil
                             authorizationService:_authorizationService];
}

// Returns an auth state whose token response grants `scopes`. The OIDTokenResponse test helpers
// always grant OIDAuthorizationRequestTestingScope2, so this builds the response directly.
- (OIDAuthState *)authStateWithGrantedScopes:(NSArray<NSString *> *)scopes
                                 accessToken:(NSString *)accessToken {
  return [self authStateWithScopeString:[OIDScopeUtilities scopesWithArray:scopes]
                            accessToken:accessToken];
}

// Returns an auth state whose token response carries `scopeString` verbatim as its `scope`
// parameter, or no `scope` parameter at all when `scopeString` is nil.
- (OIDAuthState *)authStateWithScopeString:(nullable NSString *)scopeString
                               accessToken:(NSString *)accessToken {
  NSMutableDictionary<NSString *, NSObject<NSCopying> *> *parameters = [@{
    @"access_token" : accessToken,
    @"expires_in" : @(kAccessTokenExpiresIn),
    @"token_type" : @"example_token_type",
    @"refresh_token" : kNewRefreshToken,
    @"id_token" : [self idTokenWithExpiresIn:kNewIDTokenExpiresIn],
  } mutableCopy];
  if (scopeString) {
    parameters[@"scope"] = scopeString;
  }
  OIDTokenResponse *tokenResponse =
      [[OIDTokenResponse alloc] initWithRequest:[OIDTokenRequest testInstance]
                                     parameters:parameters];
  return [OIDAuthState testInstanceWithTokenResponse:tokenResponse];
}

- (NSString *)idTokenWithExpiresIn:(NSTimeInterval)expiresIn {
  // The expireTime should be based on 1970.
  NSTimeInterval expireTime = [[NSDate date] timeIntervalSince1970] + expiresIn;
  return [OIDTokenResponse idTokenWithSub:kUserID exp:@(expireTime)];
}

- (void)verifyUser:(GIDGoogleUser *)user accessTokenExpiresIn:(NSTimeInterval)expiresIn {
  NSDate *expectedAccessTokenExpirationDate = [[NSDate date] dateByAddingTimeInterval:expiresIn];
  XCTAssertEqualWithAccuracy([user.accessToken.expirationDate timeIntervalSince1970],
                             [expectedAccessTokenExpirationDate timeIntervalSince1970],
                             kTimeAccuracy);
}

- (void)verifyUser:(GIDGoogleUser *)user idTokenExpiresIn:(NSTimeInterval)expiresIn {
  NSDate *expectedIDTokenExpirationDate = [[NSDate date] dateByAddingTimeInterval:expiresIn];
  XCTAssertEqualWithAccuracy([user.idToken.expirationDate timeIntervalSince1970],
                             [expectedIDTokenExpirationDate timeIntervalSince1970], kTimeAccuracy);
}

- (NSError *)fakeError {
  return [NSError errorWithDomain:@"fake.domain" code:-1 userInfo:nil];
}

@end
