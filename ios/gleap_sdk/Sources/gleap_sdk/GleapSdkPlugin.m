#import "./include/gleap_sdk/GleapSdkPlugin.h"
// CocoaPods exposes the Gleap pod as <Gleap/Gleap.h>; Swift Package Manager as the Gleap module.
#if __has_include(<Gleap/Gleap.h>)
#import <Gleap/Gleap.h>
#else
@import Gleap;
#endif

@interface GleapSdkPlugin () <GleapDelegate>

@property(retain, nonatomic) FlutterMethodChannel *methodChannel;

@end

// Set by stopNetworkLogging, cleared by startNetworkLogging. The native SDK starts network
// recording when the config enables network logs, so an explicit stop is applied again once the
// config has loaded. Process-wide like the native SDK's recorder.
static BOOL gleapNetworkLoggingStoppedByApp = NO;

// The Project ID (formerly the SDK key). Native iOS SDK 19.5.0+ has initializeWithProjectId:
// (initializeWithToken: is deprecated there); 19.4.0 only has initializeWithToken:, which takes the
// same value. Looked up at runtime so this builds and runs against both.
static void GleapInitializeWithProjectId(NSString *projectId) {
    SEL projectIdSelector = NSSelectorFromString(@"initializeWithProjectId:");
    if ([Gleap respondsToSelector:projectIdSelector]) {
        void (*initializeWithProjectId)(id, SEL, NSString *) =
            (void (*)(id, SEL, NSString *))[Gleap methodForSelector:projectIdSelector];
        initializeWithProjectId([Gleap class], projectIdSelector, projectId);
        return;
    }
    SEL tokenSelector = NSSelectorFromString(@"initializeWithToken:");
    void (*initializeWithToken)(id, SEL, NSString *) =
        (void (*)(id, SEL, NSString *))[Gleap methodForSelector:tokenSelector];
    initializeWithToken([Gleap class], tokenSelector, projectId);
}

@implementation GleapSdkPlugin
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
  FlutterMethodChannel *channel =
      [FlutterMethodChannel methodChannelWithName:@"gleap_sdk"
                                  binaryMessenger:[registrar messenger]];
  GleapSdkPlugin *instance = [[GleapSdkPlugin alloc] init];
  instance.methodChannel = channel;
  [registrar addMethodCallDelegate:instance channel:channel];
}

- (void)initSDK {
  Gleap.sharedInstance.delegate = self;
  [Gleap setApplicationType:FLUTTER];
}

- (void)detachFromEngineForRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  @synchronized(self) {
    self.methodChannel = nil;
  }
}

// Capture requests: before the native SDK collects the logs for a request, Dart hands over the
// network logs it still buffers (pushed at most every 500 ms otherwise). The SDK waits at most
// 500 ms for done, which may be called from any thread.
- (void)registerLogFlushHandler {
  __weak typeof(self) weakSelf = self;
  [Gleap setLogFlushHandler:^(void (^done)(void)) {
    dispatch_async(dispatch_get_main_queue(), ^{
      FlutterMethodChannel *channel = weakSelf.methodChannel;
      if (channel == nil) {
        done();
        return;
      }
      @try {
        [channel invokeMethod:@"flushLogs"
                    arguments:nil
                       result:^(id _Nullable flushResult) {
          done();
        }];
      } @catch (NSException *exception) {
        done();
      }
    });
  }];
}

- (void)feedbackFlowStarted:(NSDictionary *)feedbackAction {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"feedbackFlowStarted"
                            arguments:feedbackAction];
    }
  });
}

- (void)feedbackSent:(NSDictionary *)data {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"feedbackSent" arguments:data];
    }
  });
}

- (void)outboundSent:(NSDictionary *)data {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"outboundSent" arguments:data];
    }
  });
}

- (void)configLoaded:(NSDictionary *)config {
  // An explicit stopNetworkLogging wins over the dashboard setting.
  if (gleapNetworkLoggingStoppedByApp) {
    [Gleap stopNetworkRecording];
  }
}

- (void)initialized {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"initialized" arguments:@{}];
    }
  });
}

// GleapDelegate declares feedbackSendingFailed: with the error data; the SDK never calls a
// variant without it.
- (void)feedbackSendingFailed:(NSDictionary *)data {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"feedbackSendingFailed" arguments:data ?: @{}];
    }
  });
}

- (void)customActionCalled:(NSString *)customAction {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"customActionTriggered"
                            arguments:@{@"name" : customAction}];
    }
  });
}

- (void)widgetOpened {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"widgetOpened" arguments:@{}];
    }
  });
}

- (void)widgetClosed {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"widgetClosed" arguments:@{}];
    }
  });
}

- (void)registerPushMessageGroup:(NSString *)pushMessageGroup {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"registerPushMessageGroup"
                            arguments:pushMessageGroup];
    }
  });
}

- (void)unregisterPushMessageGroup:(NSString *)pushMessageGroup {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"unregisterPushMessageGroup"
                            arguments:pushMessageGroup];
    }
  });
}

- (void)onToolExecution:(NSDictionary *)toolExecution {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"toolExecution" arguments:toolExecution];
    }
  });
}

- (void)notificationCountUpdated:(int)count {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"notificationCountUpdated"
                            arguments:@(count)];
    }
  });
}

- (void)bannerHeightChanged:(CGFloat)height {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self.methodChannel != nil) {
      [self.methodChannel invokeMethod:@"bannerHeightChanged"
                            arguments:@(height)];
    }
  });
}

- (void)handleMethodCall:(FlutterMethodCall *)call
                  result:(FlutterResult)result {
  if ([@"initialize" isEqualToString:call.method]) {

    // The Project ID (formerly the SDK key): projectId, or the former token argument.
    id projectId = call.arguments[@"projectId"];
    if (![projectId isKindOfClass:[NSString class]] || [projectId length] == 0) {
      projectId = call.arguments[@"token"];
    }
    GleapInitializeWithProjectId(projectId);
    [Gleap trackEvent:@"pageView" withData:@{@"page" : @"MainPage"}];
    [self registerLogFlushHandler];

    dispatch_async(dispatch_get_main_queue(), ^{
      [self initSDK];
    });
    result(nil);
  } else if ([@"startFeedbackFlow" isEqualToString:call.method]) {
    [Gleap startFeedbackFlow:call.arguments[@"action"]
              showBackButton:[call.arguments[@"showBackButton"] boolValue]];
    result(nil);
  } else if ([@"sendSilentCrashReport" isEqualToString:call.method]) {
    GleapBugSeverity prio = MEDIUM;

    if ([call.arguments[@"severity"] isEqualToString:@"LOW"]) {
      prio = LOW;
    } else if ([call.arguments[@"severity"] isEqualToString:@"MEDIUM"]) {
      prio = MEDIUM;
    } else if ([call.arguments[@"severity"] isEqualToString:@"HIGH"]) {
      prio = HIGH;
    }

    [Gleap sendSilentCrashReportWith:call.arguments[@"description"]
                         andSeverity:prio
                    andDataExclusion:call.arguments[@"excludeData"]
                       andCompletion:^(bool success){
                       }];

    result(nil);
  } else if ([@"identify" isEqualToString:call.method]) {
    GleapUserProperty *userProperty = [[GleapUserProperty alloc] init];
    NSDictionary *propertyData = call.arguments[@"userProperties"];
    if ([propertyData objectForKey:@"name"] != nil) {
      userProperty.name = [propertyData objectForKey:@"name"];
    }
    if ([propertyData objectForKey:@"email"] != nil) {
      userProperty.email = [propertyData objectForKey:@"email"];
    }
    if ([propertyData objectForKey:@"phone"] != nil) {
      userProperty.phone = [propertyData objectForKey:@"phone"];
    }
    if ([propertyData objectForKey:@"plan"] != nil) {
      userProperty.plan = [propertyData objectForKey:@"plan"];
    }
    if ([propertyData objectForKey:@"companyName"] != nil) {
      userProperty.companyName = [propertyData objectForKey:@"companyName"];
    }
    if ([propertyData objectForKey:@"companyId"] != nil) {
      userProperty.companyId = [propertyData objectForKey:@"companyId"];
    }
    if ([propertyData objectForKey:@"avatar"] != nil) {
      userProperty.avatar = [propertyData objectForKey:@"avatar"];
    }
    if ([propertyData objectForKey:@"value"] != nil) {
      userProperty.value = [propertyData objectForKey:@"value"];
    }
    if ([propertyData objectForKey:@"sla"] != nil) {
      userProperty.sla = [propertyData objectForKey:@"sla"];
    }
    if ([propertyData objectForKey:@"customData"] != nil) {
      userProperty.customData = [propertyData objectForKey:@"customData"];
    }

    [Gleap identifyUserWith:call.arguments[@"userId"]
                    andData:userProperty
                andUserHash:call.arguments[@"userHash"]];
    result(nil);
  } else if ([@"identifyContact" isEqualToString:call.method]) {
    GleapUserProperty *userProperty = [[GleapUserProperty alloc] init];
    NSDictionary *propertyData = call.arguments[@"userProperties"];
    if ([propertyData objectForKey:@"name"] != nil) {
      userProperty.name = [propertyData objectForKey:@"name"];
    }
    if ([propertyData objectForKey:@"email"] != nil) {
      userProperty.email = [propertyData objectForKey:@"email"];
    }
    if ([propertyData objectForKey:@"phone"] != nil) {
      userProperty.phone = [propertyData objectForKey:@"phone"];
    }
    if ([propertyData objectForKey:@"plan"] != nil) {
      userProperty.plan = [propertyData objectForKey:@"plan"];
    }
    if ([propertyData objectForKey:@"companyName"] != nil) {
      userProperty.companyName = [propertyData objectForKey:@"companyName"];
    }
    if ([propertyData objectForKey:@"companyId"] != nil) {
      userProperty.companyId = [propertyData objectForKey:@"companyId"];
    }
    if ([propertyData objectForKey:@"avatar"] != nil) {
      userProperty.avatar = [propertyData objectForKey:@"avatar"];
    }
    if ([propertyData objectForKey:@"value"] != nil) {
      userProperty.value = [propertyData objectForKey:@"value"];
    }
    if ([propertyData objectForKey:@"sla"] != nil) {
      userProperty.sla = [propertyData objectForKey:@"sla"];
    }
    if ([propertyData objectForKey:@"customData"] != nil) {
      userProperty.customData = [propertyData objectForKey:@"customData"];
    }

    [Gleap identifyContact:call.arguments[@"userId"]
                   andData:userProperty
               andUserHash:call.arguments[@"userHash"]];
    result(nil);
  } else if ([@"updateContact" isEqualToString:call.method]) {
    GleapUserProperty *userProperty = [[GleapUserProperty alloc] init];
    NSDictionary *propertyData = call.arguments[@"userProperties"];
    if ([propertyData objectForKey:@"name"] != nil) {
      userProperty.name = [propertyData objectForKey:@"name"];
    }
    if ([propertyData objectForKey:@"email"] != nil) {
      userProperty.email = [propertyData objectForKey:@"email"];
    }
    if ([propertyData objectForKey:@"phone"] != nil) {
      userProperty.phone = [propertyData objectForKey:@"phone"];
    }
    if ([propertyData objectForKey:@"plan"] != nil) {
      userProperty.plan = [propertyData objectForKey:@"plan"];
    }
    if ([propertyData objectForKey:@"companyName"] != nil) {
      userProperty.companyName = [propertyData objectForKey:@"companyName"];
    }
    if ([propertyData objectForKey:@"companyId"] != nil) {
      userProperty.companyId = [propertyData objectForKey:@"companyId"];
    }
    if ([propertyData objectForKey:@"avatar"] != nil) {
      userProperty.avatar = [propertyData objectForKey:@"avatar"];
    }
    if ([propertyData objectForKey:@"value"] != nil) {
      userProperty.value = [propertyData objectForKey:@"value"];
    }
    if ([propertyData objectForKey:@"sla"] != nil) {
      userProperty.sla = [propertyData objectForKey:@"sla"];
    }
    if ([propertyData objectForKey:@"customData"] != nil) {
      userProperty.customData = [propertyData objectForKey:@"customData"];
    }

    [Gleap updateContact:userProperty];
    result(nil);
  } else if ([@"clearIdentity" isEqualToString:call.method]) {
    [Gleap clearIdentity];
    result(nil);
  } else if ([@"setUserJwt" isEqualToString:call.method]) {
    id token = call.arguments[@"token"];
    [Gleap setUserJwt:[token isKindOfClass:[NSString class]] ? token : @""];
    result(nil);
  } else if ([@"setSessionDuration" isEqualToString:call.method]) {
    id milliseconds = call.arguments[@"milliseconds"];
    [Gleap setSessionDuration:[milliseconds isKindOfClass:[NSNumber class]] ? [milliseconds integerValue] : 0];
    result(nil);
  } else if ([@"setAuthTokens" isEqualToString:call.method]) {
    // A null value arrives as NSNull and removes the token.
    id tokens = call.arguments[@"tokens"];
    [Gleap setAuthTokens:[tokens isKindOfClass:[NSDictionary class]] ? tokens : @{}];
    result(nil);
  } else if ([@"setUserJwtProviderEnabled" isEqualToString:call.method]) {
    if (![call.arguments[@"enabled"] boolValue]) {
      [Gleap setUserJwtProvider:nil];
      result(nil);
      return;
    }
    // The provider runs in Dart (requestUserJwt); the native SDK keeps the
    // rules (one call at a time, 10 s timeout, 30 s pause after a failure).
    __weak typeof(self) weakSelf = self;
    [Gleap setUserJwtProvider:^(void (^completion)(NSString *_Nullable token)) {
      dispatch_async(dispatch_get_main_queue(), ^{
        if (weakSelf.methodChannel == nil) {
          completion(nil);
          return;
        }
        [weakSelf.methodChannel invokeMethod:@"requestUserJwt"
                                   arguments:nil
                                      result:^(id _Nullable channelResult) {
          completion([channelResult isKindOfClass:[NSString class]] &&
                             [channelResult length] > 0
                         ? channelResult
                         : nil);
        }];
      });
    }];
    result(nil);
  } else if ([@"setLanguage" isEqualToString:call.method]) {
    [Gleap setLanguage:call.arguments[@"language"]];
    result(nil);
  } else if ([@"attachCustomData" isEqualToString:call.method]) {
    [Gleap attachCustomData:call.arguments[@"customData"]];
    result(nil);
  } else if ([@"preFillForm" isEqualToString:call.method]) {
    [Gleap preFillForm:call.arguments[@"formData"]];
    result(nil);
  } else if ([@"setCustomData" isEqualToString:call.method]) {
    [Gleap setCustomData:call.arguments[@"value"]
                  forKey:call.arguments[@"key"]];
    result(nil);
  } else if ([@"removeCustomDataForKey" isEqualToString:call.method]) {
    [Gleap removeCustomDataForKey:call.arguments[@"key"]];
    result(nil);
  } else if ([@"clearCustomData" isEqualToString:call.method]) {
    [Gleap clearCustomData];
    result(nil);
  } else if ([@"trackEvent" isEqualToString:call.method]) {
    [Gleap trackEvent:call.arguments[@"name"] withData:call.arguments[@"data"]];
    result(nil);
  } else if ([@"trackPage" isEqualToString:call.method]) {
    [Gleap trackEvent:@"pageView"
             withData:@{@"page" : call.arguments[@"pageName"]}];
    result(nil);
  } else if ([@"setActivationMethods" isEqualToString:call.method]) {
    NSArray *activationMethods = call.arguments[@"activationMethods"];
    NSMutableArray *internalActivationMethods = [[NSMutableArray alloc] init];
    for (int i = 0; i < activationMethods.count; i++) {
      if ([[activationMethods objectAtIndex:i] isEqualToString:@"SHAKE"]) {
        [internalActivationMethods addObject:@(SHAKE)];
      }
      if ([[activationMethods objectAtIndex:i] isEqualToString:@"SCREENSHOT"]) {
        [internalActivationMethods addObject:@(SCREENSHOT)];
      }
    }
    // An empty list turns the activation methods off. The native SDK reads an empty array as
    // "use the dashboard settings", NONE alone as "none".
    if (internalActivationMethods.count == 0) {
      [internalActivationMethods addObject:@(NONE)];
    }

    [Gleap setActivationMethods:internalActivationMethods];
    result(nil);
  } else if ([@"addAttachment" isEqualToString:call.method]) {
    NSData *fileData = [[NSData alloc]
        initWithBase64EncodedString:call.arguments[@"base64file"]
                            options:0];
    if (fileData != nil) {
      [Gleap addAttachmentWithData:fileData
                           andName:call.arguments[@"fileName"]];
      result(nil);

    } else {
      result(nil);
    }
  } else if ([@"attachNetworkLogs" isEqualToString:call.method]) {
    // Replaces the network logs attached from Dart (full list every time).
    id networkLogs = call.arguments[@"networkLogs"];
    if (![networkLogs isKindOfClass:[NSArray class]]) {
      networkLogs = @[];
    }
    [Gleap attachExternalData:@{@"networkLogs" : networkLogs}];
    result(nil);
  } else if ([@"startNetworkLogging" isEqualToString:call.method]) {
    gleapNetworkLoggingStoppedByApp = NO;
    [Gleap startNetworkRecording];
    result(nil);
  } else if ([@"stopNetworkLogging" isEqualToString:call.method]) {
    gleapNetworkLoggingStoppedByApp = YES;
    [Gleap stopNetworkRecording];
    result(nil);
  } else if ([@"removeAllAttachments" isEqualToString:call.method]) {
    [Gleap removeAllAttachments];
    result(nil);
  } else if ([@"enableDebugConsoleLog" isEqualToString:call.method]) {
    [Gleap enableDebugConsoleLog];
    result(nil);
  } else if ([@"openWidget" isEqualToString:call.method]) {
    [Gleap open];
    result(nil);
  } else if ([@"closeWidget" isEqualToString:call.method]) {
    [Gleap close];
    result(nil);
  } else if ([@"setApiUrl" isEqualToString:call.method]) {
    [Gleap setApiUrl:call.arguments[@"url"]];
    result(nil);
  } else if ([@"setFrameUrl" isEqualToString:call.method]) {
    [Gleap setFrameUrl:call.arguments[@"url"]];
    result(nil);
  } else if ([@"setRegion" isEqualToString:call.method]) {
    [Gleap setRegion:call.arguments[@"region"]];
    result(nil);
  } else if ([@"setWSApiUrl" isEqualToString:call.method]) {
    [Gleap setWSApiUrl:call.arguments[@"url"]];
    result(nil);
  } else if ([@"setRealtimeHost" isEqualToString:call.method]) {
    [Gleap setRealtimeHost:call.arguments[@"host"]];
    result(nil);
  } else if ([@"setBannerUrl" isEqualToString:call.method]) {
    [Gleap setBannerUrl:call.arguments[@"url"]];
    result(nil);
  } else if ([@"setModalUrl" isEqualToString:call.method]) {
    [Gleap setModalUrl:call.arguments[@"url"]];
    result(nil);
  } else if ([@"getBannerHeight" isEqualToString:call.method]) {
    result(@([Gleap bannerHeight]));
  } else if ([@"isOpened" isEqualToString:call.method]) {
    BOOL isOpened = [Gleap isOpened];
    result(@(isOpened));
  } else if ([@"log" isEqualToString:call.method]) {
    GleapLogLevel logLevel = INFO;

    if ([call.arguments[@"logLevel"] isEqualToString:@"INFO"]) {
      logLevel = INFO;
    } else if ([call.arguments[@"logLevel"] isEqualToString:@"WARNING"]) {
      logLevel = WARNING;
    } else if ([call.arguments[@"logLevel"] isEqualToString:@"ERROR"]) {
      logLevel = ERROR;
    }

    [Gleap log:call.arguments[@"message"] withLogLevel:logLevel];
    result(nil);
  } else if ([@"disableConsoleLog" isEqualToString:call.method]) {
    [Gleap disableConsoleLog];
    result(nil);
  } else if ([@"showFeedbackButton" isEqualToString:call.method]) {
    [Gleap showFeedbackButton:[call.arguments[@"visible"] boolValue]];
    result(nil);
  } else if ([@"openChecklists" isEqualToString:call.method]) {
    @try {
      [Gleap openChecklists:[call.arguments[@"showBackButton"] boolValue]];
    } @catch (NSException *exception) {
      [Gleap openChecklists];
    }
    result(nil);
  } else if ([@"openChecklist" isEqualToString:call.method]) {
    [Gleap openChecklist:call.arguments[@"checklistId"]
        andShowBackButton:[call.arguments[@"showBackButton"] boolValue]];
    result(nil);
  } else if ([@"startChecklist" isEqualToString:call.method]) {
    [Gleap startChecklist:call.arguments[@"outboundId"]
        andShowBackButton:[call.arguments[@"showBackButton"] boolValue]];
    result(nil);
  } else if ([@"openNews" isEqualToString:call.method]) {
    @try {
      [Gleap openNews:[call.arguments[@"showBackButton"] boolValue]];
    } @catch (NSException *exception) {
      [Gleap openNews];
    }
    result(nil);
  } else if ([@"openNewsArticle" isEqualToString:call.method]) {
    [Gleap openNewsArticle:call.arguments[@"articleId"]
         andShowBackButton:[call.arguments[@"showBackButton"] boolValue]];
    result(nil);
  } else if ([@"openFeatureRequests" isEqualToString:call.method]) {
    @try {
      [Gleap openFeatureRequests:[call.arguments[@"showBackButton"] boolValue]];
    } @catch (NSException *exception) {
      [Gleap openFeatureRequests];
    }
    result(nil);
  } else if ([@"openHelpCenter" isEqualToString:call.method]) {
    [Gleap openHelpCenter:[call.arguments[@"showBackButton"] boolValue]];
    result(nil);
  } else if ([@"openHelpCenterArticle" isEqualToString:call.method]) {
    @try {
      [Gleap
          openHelpCenterArticle:call.arguments[@"articleId"]
              andShowBackButton:[call.arguments[@"showBackButton"] boolValue]];
    } @catch (NSException *exception) {
    }
    result(nil);
  } else if ([@"askAI" isEqualToString:call.method]) {
    @try {
      [Gleap
          askAI:call.arguments[@"question"]
              andShowBackButton:[call.arguments[@"showBackButton"] boolValue]];
    } @catch (NSException *exception) {
    }
    result(nil);
  } else if ([@"openHelpCenterCollection" isEqualToString:call.method]) {
    @try {
      [Gleap openHelpCenterCollection:call.arguments[@"collectionId"]
                    andShowBackButton:[call.arguments[@"showBackButton"]
                                          boolValue]];
    } @catch (NSException *exception) {
    }
    result(nil);
  } else if ([@"searchHelpCenter" isEqualToString:call.method]) {
    @try {
      [Gleap searchHelpCenter:call.arguments[@"term"]
            andShowBackButton:[call.arguments[@"showBackButton"] boolValue]];
    } @catch (NSException *exception) {
    }
    result(nil);
  } else if ([@"isUserIdentified" isEqualToString:call.method]) {
    BOOL isIdentified = [Gleap isUserIdentified];
    result(@(isIdentified));
  } else if ([@"getIdentity" isEqualToString:call.method]) {
    NSDictionary *userIdentity = [Gleap getIdentity];
    result(userIdentity);
  } else if ([@"showSurvey" isEqualToString:call.method]) {
    GleapSurveyFormat surveyFormat = SURVEY;
    if (call.arguments[@"format"] != nil &&
        [call.arguments[@"format"] isEqualToString:@"survey_full"]) {
      surveyFormat = SURVEY_FULL;
    }

    [Gleap showSurvey:call.arguments[@"surveyId"] andFormat:surveyFormat];
    result(nil);
  } else if ([@"setTags" isEqualToString:call.method]) {
    [Gleap setTags:call.arguments[@"tags"]];
    result(nil);
  } else if ([@"setDisableInAppNotifications" isEqualToString:call.method]) {
    [Gleap setDisableInAppNotifications:[call.arguments[@"disable"] boolValue]];
    result(nil);
  } else if ([@"setNotificationContainerOffset" isEqualToString:call.method]) {
    NSNumber *x = call.arguments[@"x"];
    NSNumber *y = call.arguments[@"y"];

    if (x != nil && y != nil) {
      [Gleap setNotificationContainerOffsetX:[x integerValue] y:[y integerValue]];
    }
    result(nil);
  } else if ([@"openConversation" isEqualToString:call.method]) {
    [Gleap openConversation:call.arguments[@"shareToken"]];
    result(nil);
  } else if ([@"openConversations" isEqualToString:call.method]) {
    [Gleap openConversations];
    result(nil);
  } else if ([@"openProtectedFileFromUrl" isEqualToString:call.method]) {
    NSString *urlString = call.arguments[@"url"];
    NSURL *url = nil;
    if ([urlString isKindOfClass:[NSString class]]) {
      url = [NSURL URLWithString:urlString];
    }
    BOOL willOpen = url != nil && [Gleap openProtectedFileFromURL:url];
    result(@(willOpen));
  } else if ([@"handlePushNotification" isEqualToString:call.method]) {
    [Gleap handlePushNotification:call.arguments[@"data"]];
    result(nil);
  } else if ([@"startBot" isEqualToString:call.method]) {
    [Gleap startBot:call.arguments[@"botId"]
        showBackButton:[call.arguments[@"showBackButton"] boolValue]];
    result(nil);
  } else if ([@"startClassicForm" isEqualToString:call.method]) {
    [Gleap startClassicForm:call.arguments[@"formId"]
             showBackButton:[call.arguments[@"showBackButton"] boolValue]];
    result(nil);
  } else if ([@"startConversation" isEqualToString:call.method]) {
    [Gleap startConversation:[call.arguments[@"showBackButton"] boolValue]];
    result(nil);
  } else if ([@"setNetworkLogsBlacklist" isEqualToString:call.method]) {
    [Gleap setNetworkLogsBlacklist:call.arguments[@"blacklist"]];
    result(nil);
  } else if ([@"setNetworkLogPropsToIgnore" isEqualToString:call.method]) {
    [Gleap
        setNetworkLogPropsToIgnore:call.arguments[@"networkLogPropsToIgnore"]];
    result(nil);
  } else if ([@"setEnvDataPropsToIgnore" isEqualToString:call.method]) {
    [Gleap setEnvDataPropsToIgnore:call.arguments[@"envDataPropsToIgnore"]];
    result(nil);
  } else if ([@"setDisableEnvData" isEqualToString:call.method]) {
    [Gleap setDisableEnvData:[call.arguments[@"disable"] boolValue]];
    result(nil);
  } else if ([@"setColorScheme" isEqualToString:call.method]) {
    // Unset colors arrive as NSNull from the method channel.
    id lightBackgroundColor = call.arguments[@"lightBackgroundColor"];
    id darkBackgroundColor = call.arguments[@"darkBackgroundColor"];
    [Gleap setColorScheme:call.arguments[@"colorScheme"]
        lightBackgroundColor:[lightBackgroundColor isKindOfClass:[NSString class]]
                                 ? lightBackgroundColor
                                 : nil
         darkBackgroundColor:[darkBackgroundColor isKindOfClass:[NSString class]]
                                 ? darkBackgroundColor
                                 : nil];
    result(nil);
  } else if ([@"setCaptureEnabled" isEqualToString:call.method]) {
    [Gleap setCaptureEnabled:[call.arguments[@"enabled"] boolValue]];
    result(nil);
  } else if ([@"setRemoteLogCollectionEnabled" isEqualToString:call.method]) {
    [Gleap setRemoteLogCollectionEnabled:[call.arguments[@"enabled"] boolValue]];
    result(nil);
  } else if ([@"registerAgentTool" isEqualToString:call.method]) {
    NSString *toolName = call.arguments[@"name"];
    __weak typeof(self) weakSelf = self;
    [Gleap registerAgentTool:toolName
                     handler:^(NSDictionary *params,
                               GleapAgentToolCompletion completion) {
      dispatch_async(dispatch_get_main_queue(), ^{
        if (weakSelf.methodChannel == nil) {
          completion(@"Tool execution failed: bridge error.");
          return;
        }

        [weakSelf.methodChannel
            invokeMethod:@"agentToolExecution"
               arguments:@{@"name" : toolName, @"params" : params ?: @{}}
                  result:^(id _Nullable channelResult) {
          if ([channelResult isKindOfClass:[NSString class]]) {
            completion(channelResult);
          } else {
            completion(@"Tool execution failed: bridge error.");
          }
        }];
      });
    }];
    result(nil);
  } else if ([@"setTicketAttribute" isEqualToString:call.method]) {
    [Gleap setTicketAttributeWithKey:call.arguments[@"key"]
                               value:call.arguments[@"value"]];
    result(nil);
  } else if ([@"unsetTicketAttribute" isEqualToString:call.method]) {
    [Gleap unsetTicketAttributeWithKey: call.arguments[@"key"]];
    result(nil);
  } else if ([@"clearTicketAttributes" isEqualToString:call.method]) {
    [Gleap clearTicketAttributes];
    result(nil);
  } else {
    result(FlutterMethodNotImplemented);
  }
}

@end
