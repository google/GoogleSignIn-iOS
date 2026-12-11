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

#if TARGET_OS_IOS && !TARGET_OS_MACCATALYST

#import <UIKit/UIKit.h>
#import <XCTest/XCTest.h>

#import "GoogleSignIn/Sources/GIDApplication/Fake/GIDFakeApplication.h"
#import "GoogleSignIn/Sources/GIDEMMAlertPresenter/Fake/GIDFakeEMMAlertPresenter.h"
#import "GoogleSignIn/Sources/GIDEMMErrorHandler.h"
#import "GoogleSignIn/Sources/GIDSignInStrings.h"
#import "GoogleSignIn/Tests/Unit/UIAlertAction+Testing.h"

NS_ASSUME_NONNULL_BEGIN

// Records how, and whether, a GIDEMMErrorHandler completion was called.
@interface GIDEMMCompletionSpy : NSObject
@property(nonatomic, readonly) NSInteger callCount;
@property(nonatomic, readonly) BOOL handled;
// A completion to pass to -handleErrorFromResponse:completion:.
- (void (^)(BOOL handled))completion;
@end

@implementation GIDEMMCompletionSpy

- (void (^)(BOOL handled))completion {
  return ^(BOOL handled) {
    self->_callCount++;
    self->_handled = handled;
  };
}

@end

// Unit test for GIDEMMErrorHandler.
@interface GIDEMMErrorHandlerTest : XCTestCase
@end

@implementation GIDEMMErrorHandlerTest {
  // The window the fake application reports as key.
  UIWindow *_keyWindow;
  // The fake application that the handler gets its key window from and opens URLs through.
  GIDFakeApplication *_application;
  // Records the alert the handler asks to present instead of showing it.
  GIDFakeEMMAlertPresenter *_alertPresenter;
  // The handler under test.
  GIDEMMErrorHandler *_handler;
  // The localized title of the OK action, looked up the same way the handler looks it up.
  NSString *_okTitle;
  // The localized title of the Cancel action.
  NSString *_cancelTitle;
  // The localized title of the Settings action.
  NSString *_settingsTitle;
  // The localized title of the Connect action.
  NSString *_connectTitle;
}

- (void)setUp {
  [super setUp];
  _keyWindow = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
  _application = [[GIDFakeApplication alloc] init];
  _application.keyWindow = _keyWindow;
  _alertPresenter = [[GIDFakeEMMAlertPresenter alloc] init];
  _handler = [[GIDEMMErrorHandler alloc] initWithApplication:_application
                                              alertPresenter:_alertPresenter];
  _okTitle = [GIDSignInStrings localizedStringForKey:@"OK" text:@"OK"];
  _cancelTitle = [GIDSignInStrings localizedStringForKey:@"Cancel" text:@"Cancel"];
  _settingsTitle = [GIDSignInStrings localizedStringForKey:@"SettingsAppName" text:@"Settings"];
  _connectTitle = [GIDSignInStrings localizedStringForKey:@"EmmConnectLabel" text:@"Connect"];
}

- (void)tearDown {
  _handler = nil;
  _okTitle = nil;
  _cancelTitle = nil;
  _settingsTitle = nil;
  _connectTitle = nil;
  _alertPresenter = nil;
  _application = nil;
  _keyWindow = nil;
  [super tearDown];
}

// Runs the main run loop until `condition` returns YES, for at most 1s. Records a test failure
// naming `description` if it never does.
- (void)waitUntil:(BOOL (^)(void))condition description:(NSString *)description {
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1];
  while (!condition() && [deadline timeIntervalSinceNow] > 0) {
    [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                             beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
  }
  XCTAssertTrue(condition(), @"Timed out waiting for %@.", description);
}

// Waits until the handler has asked `_alertPresenter` to present a dialog.
- (void)waitForPresentedAlert {
  BOOL (^isPresented)(void) = ^BOOL {
    return self->_alertPresenter.presentedAlert != nil;
  };
  [self waitUntil:isPresented description:@"the dialog"];
}

// Waits until the completion recorded by `spy` has been called.
- (void)waitForCompletionOfSpy:(GIDEMMCompletionSpy *)spy {
  BOOL (^isCalled)(void) = ^BOOL {
    return spy.callCount > 0;
  };
  [self waitUntil:isCalled description:@"the completion"];
}

// Returns the presented UIAlertController, or records a test failure and returns nil.
- (nullable UIAlertController *)presentedAlert {
  if (![_alertPresenter.presentedAlert isKindOfClass:[UIAlertController class]]) {
    XCTFail(@"Expected a presented UIAlertController, got %@.", _alertPresenter.presentedAlert);
    return nil;
  }
  return _alertPresenter.presentedAlert;
}

// Asserts that the alert has a title and message and that its actions have the expected titles.
- (void)assertAlert:(UIAlertController *)alert hasActionTitles:(NSArray<NSString *> *)titles {
  XCTAssertNotNil(alert.title);
  XCTAssertNotNil(alert.message);
  XCTAssertEqualObjects([alert.actions valueForKey:@"title"], titles);
}

// Invokes the handler of the alert action with the given title, or records a test failure.
- (void)tapActionTitled:(NSString *)title inAlert:(UIAlertController *)alert {
  for (UIAlertAction *action in alert.actions) {
    if ([action.title isEqualToString:title]) {
      action.actionHandler(action);
      return;
    }
  }
  XCTFail(@"No action titled '%@' in alert (found: %@).",
          title, [alert.actions valueForKey:@"title"]);
}

// Performs `action`, then asserts that `urlString` is the only URL opened through the application
// so far.
- (void)assertOnlyOpenedURLString:(NSString *)urlString afterAction:(void (^)(void))action {
  action();
  XCTAssertEqualObjects(_application.openedURLs, @[ [NSURL URLWithString:urlString] ]);
}

// Verifies that the handler doesn't handle non-exist error.
- (void)testNoError {
  GIDEMMCompletionSpy *spy = [[GIDEMMCompletionSpy alloc] init];
  [_handler handleErrorFromResponse:@{ @"abc" : @123 } completion:spy.completion];
  XCTAssertEqual(spy.callCount, 0);
  [self waitForCompletionOfSpy:spy];
  XCTAssertEqual(spy.callCount, 1);
  XCTAssertFalse(spy.handled);
  XCTAssertNil(_alertPresenter.presentedAlert);
  XCTAssertEqual(_alertPresenter.dismissCount, 0u);
  XCTAssertEqual(_application.openedURLs.count, 0u);
}

// Verifies that a non-string value under the `error` key is ignored rather than crashing.
// The value comes straight from a server JSON response and is typed `id`, so it can be any
// plist type. `-hasPrefix:` is an `NSString` method, so before the type check was added it
// raised an unrecognized selector exception on a number, array or dictionary.
- (void)testNonStringErrorValue {
  NSArray *nonStringValues = @[ @123, @[ @"emm_passcode_required" ], @{ @"a" : @"b" } ];
  for (id nonStringValue in nonStringValues) {
    GIDEMMCompletionSpy *spy = [[GIDEMMCompletionSpy alloc] init];
    NSDictionary<NSString *, id> *response = @{ @"error" : nonStringValue };
    [_handler handleErrorFromResponse:response completion:spy.completion];
    XCTAssertEqual(spy.callCount, 0);
    [self waitForCompletionOfSpy:spy];
    XCTAssertEqual(spy.callCount, 1);
    XCTAssertFalse(spy.handled);
    XCTAssertNil(_alertPresenter.presentedAlert);
    XCTAssertEqual(_alertPresenter.dismissCount, 0u);
    XCTAssertEqual(_application.openedURLs.count, 0u);
  }
}

// Verifies that the handler doesn't handle non-EMM error.
- (void)testNoEMMError {
  GIDEMMCompletionSpy *spy = [[GIDEMMCompletionSpy alloc] init];
  NSDictionary<NSString *, NSString *> *response = @{ @"error" : @"invalid_token" };
  [_handler handleErrorFromResponse:response completion:spy.completion];
  XCTAssertEqual(spy.callCount, 0);
  [self waitForCompletionOfSpy:spy];
  XCTAssertEqual(spy.callCount, 1);
  XCTAssertFalse(spy.handled);
  XCTAssertNil(_alertPresenter.presentedAlert);
  XCTAssertEqual(_alertPresenter.dismissCount, 0u);
  XCTAssertEqual(_application.openedURLs.count, 0u);
}

// Verifies that the handler handles general EMM error with user tapping 'OK'.
- (void)testGeneralEMMErrorOK {
  NSUInteger dismissCountBefore = _alertPresenter.dismissCount;
  GIDEMMCompletionSpy *spy = [[GIDEMMCompletionSpy alloc] init];
  NSDictionary<NSString *, NSString *> *response = @{ @"error" : @"emm_something_wrong" };
  [_handler handleErrorFromResponse:response completion:spy.completion];
  // The dialog is presented asynchronously on the main queue, so nothing has happened yet.
  XCTAssertEqual(spy.callCount, 0);
  XCTAssertNil(_alertPresenter.presentedAlert);

  // A second EMM error while the first dialog is pending is reported as handled, but must not
  // present a second dialog.
  GIDEMMCompletionSpy *secondSpy = [[GIDEMMCompletionSpy alloc] init];
  [_handler handleErrorFromResponse:response completion:secondSpy.completion];
  XCTAssertEqual(secondSpy.callCount, 0);
  XCTAssertNil(_alertPresenter.presentedAlert);

  [self waitForPresentedAlert];
  [self waitForCompletionOfSpy:secondSpy];
  XCTAssertEqual(secondSpy.callCount, 1);
  XCTAssertTrue(secondSpy.handled);
  XCTAssertIdentical(_alertPresenter.presentedOverKeyWindow, _keyWindow);
  UIAlertController *alert = [self presentedAlert];
  if (!alert) return;
  [self assertAlert:alert hasActionTitles:@[ _okTitle ]];
  XCTAssertEqual(spy.callCount, 0);

  [self tapActionTitled:_okTitle inAlert:alert];
  XCTAssertEqual(_application.openedURLs.count, 0u);
  XCTAssertEqual(spy.callCount, 1);
  XCTAssertTrue(spy.handled);
  XCTAssertNil(_alertPresenter.presentedAlert);
  XCTAssertEqual(_alertPresenter.dismissCount, dismissCountBefore + 1);
}

// Verifies that the pending-dialog flag is cleared when there is no key window, so a later
// EMM error can still present its dialog.
- (void)testNoKeyWindow_ClearsPendingDialogForNextError {
  NSUInteger dismissCountBefore = _alertPresenter.dismissCount;
  _application.keyWindow = nil;

  GIDEMMCompletionSpy *firstSpy = [[GIDEMMCompletionSpy alloc] init];
  NSDictionary<NSString *, NSString *> *response = @{ @"error" : @"emm_something_wrong" };
  [_handler handleErrorFromResponse:response completion:firstSpy.completion];

  [self waitForCompletionOfSpy:firstSpy];
  XCTAssertEqual(firstSpy.callCount, 1);
  XCTAssertTrue(firstSpy.handled);
  XCTAssertNil(_alertPresenter.presentedAlert);

  // Restore a working key window.
  _application.keyWindow = _keyWindow;

  GIDEMMCompletionSpy *secondSpy = [[GIDEMMCompletionSpy alloc] init];
  [_handler handleErrorFromResponse:response completion:secondSpy.completion];
  XCTAssertEqual(secondSpy.callCount, 0);

  [self waitForPresentedAlert];
  XCTAssertIdentical(_alertPresenter.presentedOverKeyWindow, _keyWindow);
  UIAlertController *alert = [self presentedAlert];
  if (!alert) return;
  [self assertAlert:alert hasActionTitles:@[ _okTitle ]];
  [self tapActionTitled:_okTitle inAlert:alert];
  XCTAssertEqual(_application.openedURLs.count, 0u);
  XCTAssertEqual(secondSpy.callCount, 1);
  XCTAssertTrue(secondSpy.handled);
  XCTAssertNil(_alertPresenter.presentedAlert);
  XCTAssertEqual(_alertPresenter.dismissCount, dismissCountBefore + 1);
}

// Verifies that the handler handles EMM screenlock required error with user tapping 'Cancel'.
- (void)testScreenlockRequiredCancel {
  NSUInteger dismissCountBefore = _alertPresenter.dismissCount;
  GIDEMMCompletionSpy *spy = [[GIDEMMCompletionSpy alloc] init];
  NSDictionary<NSString *, NSString *> *response = @{ @"error" : @"emm_passcode_required" };
  [_handler handleErrorFromResponse:response completion:spy.completion];
  // The dialog is presented asynchronously on the main queue, so nothing has happened yet.
  XCTAssertEqual(spy.callCount, 0);
  XCTAssertNil(_alertPresenter.presentedAlert);

  [self waitForPresentedAlert];
  XCTAssertIdentical(_alertPresenter.presentedOverKeyWindow, _keyWindow);
  UIAlertController *alert = [self presentedAlert];
  if (!alert) return;
  [self assertAlert:alert hasActionTitles:@[ _cancelTitle, _settingsTitle ]];
  XCTAssertEqual(spy.callCount, 0);

  [self tapActionTitled:_cancelTitle inAlert:alert];
  XCTAssertEqual(_application.openedURLs.count, 0u);
  XCTAssertEqual(spy.callCount, 1);
  XCTAssertTrue(spy.handled);
  XCTAssertNil(_alertPresenter.presentedAlert);
  XCTAssertEqual(_alertPresenter.dismissCount, dismissCountBefore + 1);
}

// Verifies that the handler handles EMM screenlock required error with user tapping 'Settings'.
- (void)testScreenlockRequiredSettings {
  NSUInteger dismissCountBefore = _alertPresenter.dismissCount;
  GIDEMMCompletionSpy *spy = [[GIDEMMCompletionSpy alloc] init];
  NSDictionary<NSString *, NSString *> *response = @{ @"error" : @"emm_passcode_required" };
  [_handler handleErrorFromResponse:response completion:spy.completion];
  // The dialog is presented asynchronously on the main queue, so nothing has happened yet.
  XCTAssertEqual(spy.callCount, 0);
  XCTAssertNil(_alertPresenter.presentedAlert);

  [self waitForPresentedAlert];
  XCTAssertIdentical(_alertPresenter.presentedOverKeyWindow, _keyWindow);
  UIAlertController *alert = [self presentedAlert];
  if (!alert) return;
  [self assertAlert:alert hasActionTitles:@[ _cancelTitle, _settingsTitle ]];
  XCTAssertEqual(spy.callCount, 0);

  [self assertOnlyOpenedURLString:UIApplicationOpenSettingsURLString afterAction:^() {
    [self tapActionTitled:_settingsTitle inAlert:alert];
  }];
  XCTAssertEqual(spy.callCount, 1);
  XCTAssertTrue(spy.handled);
  XCTAssertNil(_alertPresenter.presentedAlert);
  XCTAssertEqual(_alertPresenter.dismissCount, dismissCountBefore + 1);
}

// Verifies that the handler handles EMM app verification required error without a URL.
- (void)testAppVerificationNoURL {
  NSUInteger dismissCountBefore = _alertPresenter.dismissCount;
  GIDEMMCompletionSpy *spy = [[GIDEMMCompletionSpy alloc] init];
  NSDictionary<NSString *, NSString *> *response = @{ @"error" : @"emm_app_verification_required" };
  [_handler handleErrorFromResponse:response completion:spy.completion];
  // The dialog is presented asynchronously on the main queue, so nothing has happened yet.
  XCTAssertEqual(spy.callCount, 0);
  XCTAssertNil(_alertPresenter.presentedAlert);

  [self waitForPresentedAlert];
  XCTAssertIdentical(_alertPresenter.presentedOverKeyWindow, _keyWindow);
  UIAlertController *alert = [self presentedAlert];
  if (!alert) return;
  [self assertAlert:alert hasActionTitles:@[ _okTitle ]];
  XCTAssertEqual(spy.callCount, 0);

  [self tapActionTitled:_okTitle inAlert:alert];
  XCTAssertEqual(_application.openedURLs.count, 0u);
  XCTAssertEqual(spy.callCount, 1);
  XCTAssertTrue(spy.handled);
  XCTAssertNil(_alertPresenter.presentedAlert);
  XCTAssertEqual(_alertPresenter.dismissCount, dismissCountBefore + 1);
}

// Verifies that the handler handles EMM app verification required error user tapping 'Cancel'.
- (void)testAppVerificationCancel {
  NSUInteger dismissCountBefore = _alertPresenter.dismissCount;
  GIDEMMCompletionSpy *spy = [[GIDEMMCompletionSpy alloc] init];
  NSDictionary<NSString *, NSString *> *response =
      @{ @"error" : @"emm_app_verification_required: https://host.domain/path" };
  [_handler handleErrorFromResponse:response completion:spy.completion];
  // The dialog is presented asynchronously on the main queue, so nothing has happened yet.
  XCTAssertEqual(spy.callCount, 0);
  XCTAssertNil(_alertPresenter.presentedAlert);

  [self waitForPresentedAlert];
  XCTAssertIdentical(_alertPresenter.presentedOverKeyWindow, _keyWindow);
  UIAlertController *alert = [self presentedAlert];
  if (!alert) return;
  [self assertAlert:alert hasActionTitles:@[ _cancelTitle, _connectTitle ]];
  XCTAssertEqual(spy.callCount, 0);

  [self tapActionTitled:_cancelTitle inAlert:alert];
  XCTAssertEqual(_application.openedURLs.count, 0u);
  XCTAssertEqual(spy.callCount, 1);
  XCTAssertTrue(spy.handled);
  XCTAssertNil(_alertPresenter.presentedAlert);
  XCTAssertEqual(_alertPresenter.dismissCount, dismissCountBefore + 1);
}

// Verifies that the handler handles EMM app verification required error user tapping 'Connect'.
- (void)testAppVerificationConnect {
  NSUInteger dismissCountBefore = _alertPresenter.dismissCount;
  GIDEMMCompletionSpy *spy = [[GIDEMMCompletionSpy alloc] init];
  NSDictionary<NSString *, NSString *> *response =
      @{ @"error" : @"emm_app_verification_required: https://host.domain/path" };
  [_handler handleErrorFromResponse:response completion:spy.completion];
  // The dialog is presented asynchronously on the main queue, so nothing has happened yet.
  XCTAssertEqual(spy.callCount, 0);
  XCTAssertNil(_alertPresenter.presentedAlert);

  [self waitForPresentedAlert];
  XCTAssertIdentical(_alertPresenter.presentedOverKeyWindow, _keyWindow);
  UIAlertController *alert = [self presentedAlert];
  if (!alert) return;
  [self assertAlert:alert hasActionTitles:@[ _cancelTitle, _connectTitle ]];
  XCTAssertEqual(spy.callCount, 0);

  [self assertOnlyOpenedURLString:@"https://host.domain/path" afterAction:^() {
    [self tapActionTitled:_connectTitle inAlert:alert];
  }];
  XCTAssertEqual(spy.callCount, 1);
  XCTAssertTrue(spy.handled);
  XCTAssertNil(_alertPresenter.presentedAlert);
  XCTAssertEqual(_alertPresenter.dismissCount, dismissCountBefore + 1);
}

// Verifies that the handler can handle sequential errors independently.
- (void)testSequentialErrors {
  [self testGeneralEMMErrorOK];
  [self testScreenlockRequiredCancel];
}

@end

NS_ASSUME_NONNULL_END

#endif // TARGET_OS_IOS && !TARGET_OS_MACCATALYST
