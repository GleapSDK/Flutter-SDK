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

static NSString *_Nullable GleapStringArg(id value) {
  return [value isKindOfClass:[NSString class]] ? value : nil;
}

static NSNumber *_Nullable GleapNumberArg(id value) {
  return [value isKindOfClass:[NSNumber class]] ? value : nil;
}

static NSDictionary *_Nullable GleapDictionaryArg(id value) {
  return [value isKindOfClass:[NSDictionary class]] ? value : nil;
}

static NSArray *_Nullable GleapArrayArg(id value) {
  return [value isKindOfClass:[NSArray class]] ? value : nil;
}

static BOOL GleapBoolArg(id value, BOOL defaultValue) {
  return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : defaultValue;
}

static NSArray<NSString *> *GleapStringArrayArg(id value) {
  NSArray *rawArray = GleapArrayArg(value);
  if (rawArray == nil) {
    return @[];
  }
  NSMutableArray<NSString *> *result = [[NSMutableArray alloc] initWithCapacity:rawArray.count];
  for (id item in rawArray) {
    if ([item isKindOfClass:[NSString class]]) {
      [result addObject:item];
    }
  }
  return result;
}

static GleapUserProperty *GleapBuildUserProperty(NSDictionary *_Nullable propertyData) {
  GleapUserProperty *userProperty = [[GleapUserProperty alloc] init];
  if (propertyData == nil) {
    return userProperty;
  }
  NSString *name = GleapStringArg(propertyData[@"name"]);
  if (name != nil) {
    userProperty.name = name;
  }
  NSString *email = GleapStringArg(propertyData[@"email"]);
  if (email != nil) {
    userProperty.email = email;
  }
  NSString *phone = GleapStringArg(propertyData[@"phone"]);
  if (phone != nil) {
    userProperty.phone = phone;
  }
  NSString *plan = GleapStringArg(propertyData[@"plan"]);
  if (plan != nil) {
    userProperty.plan = plan;
  }
  NSString *companyName = GleapStringArg(propertyData[@"companyName"]);
  if (companyName != nil) {
    userProperty.companyName = companyName;
  }
  NSString *companyId = GleapStringArg(propertyData[@"companyId"]);
  if (companyId != nil) {
    userProperty.companyId = companyId;
  }
  NSString *avatar = GleapStringArg(propertyData[@"avatar"]);
  if (avatar != nil) {
    userProperty.avatar = avatar;
  }
  NSNumber *value = GleapNumberArg(propertyData[@"value"]);
  if (value != nil) {
    userProperty.value = value;
  }
  NSNumber *sla = GleapNumberArg(propertyData[@"sla"]);
  if (sla != nil) {
    userProperty.sla = sla;
  }
  NSDictionary *customData = GleapDictionaryArg(propertyData[@"customData"]);
  if (customData != nil) {
    userProperty.customData = customData;
  }
  NSString *lang = GleapStringArg(propertyData[@"lang"]);
  if (lang != nil && lang.length > 0) {
    [Gleap setLanguage:lang];
  }
  return userProperty;
}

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
  @synchronized(instance) {
    instance.methodChannel = channel;
  }
  [registrar addMethodCallDelegate:instance channel:channel];
}

- (FlutterMethodChannel *_Nullable)activeMethodChannel {
  @synchronized(self) {
    return self.methodChannel;
  }
}

- (void)initSDK {
  [Gleap setApplicationType:FLUTTER];
  Gleap.sharedInstance.delegate = self;
}

- (void)detachFromEngineForRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
  @synchronized(self) {
    self.methodChannel = nil;
  }
  if (Gleap.sharedInstance.delegate == self) {
    Gleap.sharedInstance.delegate = nil;
  }
  [Gleap setLogFlushHandler:nil];
  [Gleap setUserJwtProvider:nil];
}

// Capture requests: before the native SDK collects the logs for a request, Dart hands over the
// network logs it still buffers (pushed at most every 500 ms otherwise). The SDK waits at most
// 500 ms for done, which may be called from any thread.
- (void)registerLogFlushHandler {
  __weak typeof(self) weakSelf = self;
  [Gleap setLogFlushHandler:^(void (^done)(void)) {
    dispatch_async(dispatch_get_main_queue(), ^{
      FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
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
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"feedbackFlowStarted"
                  arguments:feedbackAction];
    }
  });
}

- (void)feedbackSent:(NSDictionary *)data {
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"feedbackSent" arguments:data];
    }
  });
}

- (void)outboundSent:(NSDictionary *)data {
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"outboundSent" arguments:data];
    }
  });
}

- (void)configLoaded:(NSDictionary *)config {
  // An explicit stopNetworkLogging wins over the dashboard setting.
  if (gleapNetworkLoggingStoppedByApp) {
    [Gleap stopNetworkRecording];
  }
  if (![config isKindOfClass:[NSDictionary class]]) {
    return;
  }
  NSArray<NSString *> *propsToIgnore = GleapStringArrayArg(config[@"networkLogPropsToIgnore"]);
  NSArray<NSString *> *blacklist = GleapStringArrayArg(config[@"networkLogBlacklist"]);
  NSDictionary *payload = @{
    @"networkLogPropsToIgnore" : propsToIgnore,
    @"networkLogBlacklist" : blacklist,
  };
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"networkLogConfigUpdated" arguments:payload];
    }
  });
}

- (void)initialized {
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"initialized" arguments:@{}];
    }
  });
}

// GleapDelegate declares feedbackSendingFailed: with the error data; the SDK never calls a
// variant without it.
- (void)feedbackSendingFailed:(NSDictionary *)data {
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"feedbackSendingFailed" arguments:data ?: @{}];
    }
  });
}

- (void)customActionCalled:(NSString *)customAction {
  NSString *actionName = GleapStringArg(customAction);
  if (actionName == nil) {
    return;
  }
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"customActionTriggered"
                  arguments:@{@"name" : actionName}];
    }
  });
}

- (void)widgetOpened {
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"widgetOpened" arguments:@{}];
    }
  });
}

- (void)widgetClosed {
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"widgetClosed" arguments:@{}];
    }
  });
}

- (void)registerPushMessageGroup:(NSString *)pushMessageGroup {
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"registerPushMessageGroup"
                  arguments:pushMessageGroup];
    }
  });
}

- (void)unregisterPushMessageGroup:(NSString *)pushMessageGroup {
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"unregisterPushMessageGroup"
                  arguments:pushMessageGroup];
    }
  });
}

- (void)onToolExecution:(NSDictionary *)toolExecution {
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"toolExecution" arguments:toolExecution];
    }
  });
}

- (void)notificationCountUpdated:(int)count {
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"notificationCountUpdated"
                  arguments:@(count)];
    }
  });
}

- (void)bannerHeightChanged:(CGFloat)height {
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
    if (channel != nil) {
      [channel invokeMethod:@"bannerHeightChanged"
                  arguments:@(height)];
    }
  });
}

- (void)handleMethodCall:(FlutterMethodCall *)call
                  result:(FlutterResult)result {
  NSDictionary *arguments = GleapDictionaryArg(call.arguments);

  if ([@"initialize" isEqualToString:call.method]) {
    // The Project ID (formerly the SDK key): projectId, or the former token argument.
    NSString *projectId = GleapStringArg(arguments[@"projectId"]);
    if (projectId == nil || projectId.length == 0) {
      projectId = GleapStringArg(arguments[@"token"]);
    }
    [self initSDK];
    if (projectId != nil && projectId.length > 0) {
      GleapInitializeWithProjectId(projectId);
    }
    [Gleap trackEvent:@"pageView" withData:@{@"page" : @"MainPage"}];
    [self registerLogFlushHandler];
    result(nil);
  } else if ([@"startFeedbackFlow" isEqualToString:call.method]) {
    [Gleap startFeedbackFlow:GleapStringArg(arguments[@"action"])
              showBackButton:GleapBoolArg(arguments[@"showBackButton"], YES)];
    result(nil);
  } else if ([@"sendSilentCrashReport" isEqualToString:call.method]) {
    GleapBugSeverity prio = MEDIUM;
    NSString *severity = GleapStringArg(arguments[@"severity"]);

    if ([severity isEqualToString:@"LOW"]) {
      prio = LOW;
    } else if ([severity isEqualToString:@"MEDIUM"]) {
      prio = MEDIUM;
    } else if ([severity isEqualToString:@"HIGH"]) {
      prio = HIGH;
    }

    [Gleap sendSilentCrashReportWith:GleapStringArg(arguments[@"description"])
                         andSeverity:prio
                    andDataExclusion:GleapDictionaryArg(arguments[@"excludeData"])
                       andCompletion:^(bool success){
                       }];

    result(nil);
  } else if ([@"identify" isEqualToString:call.method]) {
    GleapUserProperty *userProperty =
        GleapBuildUserProperty(GleapDictionaryArg(arguments[@"userProperties"]));
    [Gleap identifyContact:GleapStringArg(arguments[@"userId"])
                   andData:userProperty
               andUserHash:GleapStringArg(arguments[@"userHash"])];
    result(nil);
  } else if ([@"identifyContact" isEqualToString:call.method]) {
    GleapUserProperty *userProperty =
        GleapBuildUserProperty(GleapDictionaryArg(arguments[@"userProperties"]));
    [Gleap identifyContact:GleapStringArg(arguments[@"userId"])
                   andData:userProperty
               andUserHash:GleapStringArg(arguments[@"userHash"])];
    result(nil);
  } else if ([@"updateContact" isEqualToString:call.method]) {
    GleapUserProperty *userProperty =
        GleapBuildUserProperty(GleapDictionaryArg(arguments[@"userProperties"]));
    [Gleap updateContact:userProperty];
    result(nil);
  } else if ([@"clearIdentity" isEqualToString:call.method]) {
    [Gleap clearIdentity];
    result(nil);
  } else if ([@"setUserJwt" isEqualToString:call.method]) {
    NSString *token = GleapStringArg(arguments[@"token"]);
    [Gleap setUserJwt:token != nil ? token : @""];
    result(nil);
  } else if ([@"setSessionDuration" isEqualToString:call.method]) {
    NSNumber *milliseconds = GleapNumberArg(arguments[@"milliseconds"]);
    [Gleap setSessionDuration:milliseconds != nil ? [milliseconds integerValue] : 0];
    result(nil);
  } else if ([@"setAuthTokens" isEqualToString:call.method]) {
    // A null value arrives as NSNull and removes the token.
    NSDictionary *tokens = GleapDictionaryArg(arguments[@"tokens"]);
    [Gleap setAuthTokens:tokens != nil ? tokens : @{}];
    result(nil);
  } else if ([@"setUserJwtProviderEnabled" isEqualToString:call.method]) {
    if (!GleapBoolArg(arguments[@"enabled"], NO)) {
      [Gleap setUserJwtProvider:nil];
      result(nil);
      return;
    }
    // The provider runs in Dart (requestUserJwt); the native SDK keeps the
    // rules (one call at a time, 10 s timeout, 30 s pause after a failure).
    __weak typeof(self) weakSelf = self;
    [Gleap setUserJwtProvider:^(void (^completion)(NSString *_Nullable token)) {
      dispatch_async(dispatch_get_main_queue(), ^{
        FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
        if (channel == nil) {
          completion(nil);
          return;
        }
        [channel invokeMethod:@"requestUserJwt"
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
    [Gleap setLanguage:GleapStringArg(arguments[@"language"])];
    result(nil);
  } else if ([@"attachCustomData" isEqualToString:call.method]) {
    NSDictionary *customData = GleapDictionaryArg(arguments[@"customData"]);
    if (customData != nil) {
      [Gleap attachCustomData:customData];
    }
    result(nil);
  } else if ([@"preFillForm" isEqualToString:call.method]) {
    NSDictionary *formData = GleapDictionaryArg(arguments[@"formData"]);
    if (formData != nil) {
      [Gleap preFillForm:formData];
    }
    result(nil);
  } else if ([@"setCustomData" isEqualToString:call.method]) {
    [Gleap setCustomData:GleapStringArg(arguments[@"value"])
                  forKey:GleapStringArg(arguments[@"key"])];
    result(nil);
  } else if ([@"removeCustomDataForKey" isEqualToString:call.method]) {
    [Gleap removeCustomDataForKey:GleapStringArg(arguments[@"key"])];
    result(nil);
  } else if ([@"clearCustomData" isEqualToString:call.method]) {
    [Gleap clearCustomData];
    result(nil);
  } else if ([@"trackEvent" isEqualToString:call.method]) {
    [Gleap trackEvent:GleapStringArg(arguments[@"name"])
             withData:GleapDictionaryArg(arguments[@"data"])];
    result(nil);
  } else if ([@"trackPage" isEqualToString:call.method]) {
    NSString *pageName = GleapStringArg(arguments[@"pageName"]);
    if (pageName != nil) {
      [Gleap trackEvent:@"pageView" withData:@{@"page" : pageName}];
    }
    result(nil);
  } else if ([@"setActivationMethods" isEqualToString:call.method]) {
    NSArray<NSString *> *activationMethods = GleapStringArrayArg(arguments[@"activationMethods"]);
    NSMutableArray *internalActivationMethods = [[NSMutableArray alloc] init];
    for (NSString *method in activationMethods) {
      if ([method isEqualToString:@"SHAKE"]) {
        [internalActivationMethods addObject:@(SHAKE)];
      }
      if ([method isEqualToString:@"SCREENSHOT"]) {
        [internalActivationMethods addObject:@(SCREENSHOT)];
      }
    }

    [Gleap setActivationMethods:internalActivationMethods];
    result(nil);
  } else if ([@"addAttachment" isEqualToString:call.method]) {
    NSString *base64file = GleapStringArg(arguments[@"base64file"]);
    NSString *fileName = GleapStringArg(arguments[@"fileName"]);
    if (base64file != nil && fileName != nil) {
      NSString *payload = base64file;
      if ([base64file hasPrefix:@"data:"]) {
        NSRange commaRange = [base64file rangeOfString:@","];
        if (commaRange.location != NSNotFound) {
          payload = [base64file substringFromIndex:commaRange.location + 1];
        }
      }
      NSData *fileData = [[NSData alloc]
          initWithBase64EncodedString:payload
                              options:NSDataBase64DecodingIgnoreUnknownCharacters];
      if (fileData != nil) {
        [Gleap addAttachmentWithData:fileData andName:fileName];
      }
    }
    result(nil);
  } else if ([@"attachNetworkLogs" isEqualToString:call.method]) {
    // Replaces the network logs attached from Dart (full list every time).
    NSArray *networkLogs = GleapArrayArg(arguments[@"networkLogs"]);
    [Gleap attachExternalData:@{@"networkLogs" : networkLogs ?: @[]}];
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
    [Gleap setApiUrl:GleapStringArg(arguments[@"url"])];
    result(nil);
  } else if ([@"setFrameUrl" isEqualToString:call.method]) {
    [Gleap setFrameUrl:GleapStringArg(arguments[@"url"])];
    result(nil);
  } else if ([@"setRegion" isEqualToString:call.method]) {
    [Gleap setRegion:GleapStringArg(arguments[@"region"])];
    result(nil);
  } else if ([@"setWSApiUrl" isEqualToString:call.method]) {
    [Gleap setWSApiUrl:GleapStringArg(arguments[@"url"])];
    result(nil);
  } else if ([@"setRealtimeHost" isEqualToString:call.method]) {
    [Gleap setRealtimeHost:GleapStringArg(arguments[@"host"])];
    result(nil);
  } else if ([@"setBannerUrl" isEqualToString:call.method]) {
    [Gleap setBannerUrl:GleapStringArg(arguments[@"url"])];
    result(nil);
  } else if ([@"setModalUrl" isEqualToString:call.method]) {
    [Gleap setModalUrl:GleapStringArg(arguments[@"url"])];
    result(nil);
  } else if ([@"getBannerHeight" isEqualToString:call.method]) {
    result(@([Gleap bannerHeight]));
  } else if ([@"isOpened" isEqualToString:call.method]) {
    BOOL isOpened = [Gleap isOpened];
    result(@(isOpened));
  } else if ([@"log" isEqualToString:call.method]) {
    GleapLogLevel logLevel = INFO;
    NSString *level = GleapStringArg(arguments[@"logLevel"]);

    if ([level isEqualToString:@"INFO"]) {
      logLevel = INFO;
    } else if ([level isEqualToString:@"WARNING"]) {
      logLevel = WARNING;
    } else if ([level isEqualToString:@"ERROR"]) {
      logLevel = ERROR;
    }

    [Gleap log:GleapStringArg(arguments[@"message"]) withLogLevel:logLevel];
    result(nil);
  } else if ([@"disableConsoleLog" isEqualToString:call.method]) {
    [Gleap disableConsoleLog];
    result(nil);
  } else if ([@"showFeedbackButton" isEqualToString:call.method]) {
    [Gleap showFeedbackButton:GleapBoolArg(arguments[@"visible"], YES)];
    result(nil);
  } else if ([@"openChecklists" isEqualToString:call.method]) {
    @try {
      [Gleap openChecklists:GleapBoolArg(arguments[@"showBackButton"], YES)];
    } @catch (NSException *exception) {
      [Gleap openChecklists];
    }
    result(nil);
  } else if ([@"openChecklist" isEqualToString:call.method]) {
    [Gleap openChecklist:GleapStringArg(arguments[@"checklistId"])
        andShowBackButton:GleapBoolArg(arguments[@"showBackButton"], YES)];
    result(nil);
  } else if ([@"startChecklist" isEqualToString:call.method]) {
    [Gleap startChecklist:GleapStringArg(arguments[@"outboundId"])
        andShowBackButton:GleapBoolArg(arguments[@"showBackButton"], YES)];
    result(nil);
  } else if ([@"openNews" isEqualToString:call.method]) {
    @try {
      [Gleap openNews:GleapBoolArg(arguments[@"showBackButton"], YES)];
    } @catch (NSException *exception) {
      [Gleap openNews];
    }
    result(nil);
  } else if ([@"openNewsArticle" isEqualToString:call.method]) {
    [Gleap openNewsArticle:GleapStringArg(arguments[@"articleId"])
         andShowBackButton:GleapBoolArg(arguments[@"showBackButton"], YES)];
    result(nil);
  } else if ([@"openFeatureRequests" isEqualToString:call.method]) {
    @try {
      [Gleap openFeatureRequests:GleapBoolArg(arguments[@"showBackButton"], YES)];
    } @catch (NSException *exception) {
      [Gleap openFeatureRequests];
    }
    result(nil);
  } else if ([@"openHelpCenter" isEqualToString:call.method]) {
    [Gleap openHelpCenter:GleapBoolArg(arguments[@"showBackButton"], YES)];
    result(nil);
  } else if ([@"openHelpCenterArticle" isEqualToString:call.method]) {
    @try {
      [Gleap
          openHelpCenterArticle:GleapStringArg(arguments[@"articleId"])
              andShowBackButton:GleapBoolArg(arguments[@"showBackButton"], YES)];
    } @catch (NSException *exception) {
    }
    result(nil);
  } else if ([@"askAI" isEqualToString:call.method]) {
    @try {
      [Gleap
          askAI:GleapStringArg(arguments[@"question"])
              andShowBackButton:GleapBoolArg(arguments[@"showBackButton"], YES)];
    } @catch (NSException *exception) {
    }
    result(nil);
  } else if ([@"openHelpCenterCollection" isEqualToString:call.method]) {
    @try {
      [Gleap openHelpCenterCollection:GleapStringArg(arguments[@"collectionId"])
                    andShowBackButton:GleapBoolArg(arguments[@"showBackButton"], YES)];
    } @catch (NSException *exception) {
    }
    result(nil);
  } else if ([@"searchHelpCenter" isEqualToString:call.method]) {
    @try {
      [Gleap searchHelpCenter:GleapStringArg(arguments[@"term"])
            andShowBackButton:GleapBoolArg(arguments[@"showBackButton"], YES)];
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
    NSString *format = GleapStringArg(arguments[@"format"]);
    if ([format isEqualToString:@"survey_full"]) {
      surveyFormat = SURVEY_FULL;
    }

    [Gleap showSurvey:GleapStringArg(arguments[@"surveyId"]) andFormat:surveyFormat];
    result(nil);
  } else if ([@"setTags" isEqualToString:call.method]) {
    [Gleap setTags:GleapStringArrayArg(arguments[@"tags"])];
    result(nil);
  } else if ([@"setDisableInAppNotifications" isEqualToString:call.method]) {
    [Gleap setDisableInAppNotifications:GleapBoolArg(arguments[@"disable"], NO)];
    result(nil);
  } else if ([@"setNotificationContainerOffset" isEqualToString:call.method]) {
    NSNumber *x = GleapNumberArg(arguments[@"x"]);
    NSNumber *y = GleapNumberArg(arguments[@"y"]);

    if (x != nil && y != nil) {
      [Gleap setNotificationContainerOffsetX:[x integerValue] y:[y integerValue]];
    }
    result(nil);
  } else if ([@"openConversation" isEqualToString:call.method]) {
    [Gleap openConversation:GleapStringArg(arguments[@"shareToken"])];
    result(nil);
  } else if ([@"openConversations" isEqualToString:call.method]) {
    [Gleap openConversations];
    result(nil);
  } else if ([@"openProtectedFileFromUrl" isEqualToString:call.method]) {
    NSString *urlString = GleapStringArg(arguments[@"url"]);
    NSURL *url = nil;
    if (urlString != nil) {
      url = [NSURL URLWithString:urlString];
    }
    BOOL willOpen = url != nil && [Gleap openProtectedFileFromURL:url];
    result(@(willOpen));
  } else if ([@"handlePushNotification" isEqualToString:call.method]) {
    NSDictionary *pushData = GleapDictionaryArg(arguments[@"data"]);
    if (pushData != nil) {
      [Gleap handlePushNotification:pushData];
    }
    result(nil);
  } else if ([@"startBot" isEqualToString:call.method]) {
    [Gleap startBot:GleapStringArg(arguments[@"botId"])
        showBackButton:GleapBoolArg(arguments[@"showBackButton"], YES)];
    result(nil);
  } else if ([@"startClassicForm" isEqualToString:call.method]) {
    [Gleap startClassicForm:GleapStringArg(arguments[@"formId"])
             showBackButton:GleapBoolArg(arguments[@"showBackButton"], YES)];
    result(nil);
  } else if ([@"startConversation" isEqualToString:call.method]) {
    [Gleap startConversation:GleapBoolArg(arguments[@"showBackButton"], YES)];
    result(nil);
  } else if ([@"setNetworkLogsBlacklist" isEqualToString:call.method]) {
    [Gleap setNetworkLogsBlacklist:GleapStringArrayArg(arguments[@"blacklist"])];
    result(nil);
  } else if ([@"setNetworkLogPropsToIgnore" isEqualToString:call.method]) {
    [Gleap setNetworkLogPropsToIgnore:GleapStringArrayArg(arguments[@"networkLogPropsToIgnore"])];
    result(nil);
  } else if ([@"setEnvDataPropsToIgnore" isEqualToString:call.method]) {
    [Gleap setEnvDataPropsToIgnore:GleapStringArrayArg(arguments[@"envDataPropsToIgnore"])];
    result(nil);
  } else if ([@"setDisableEnvData" isEqualToString:call.method]) {
    [Gleap setDisableEnvData:GleapBoolArg(arguments[@"disable"], NO)];
    result(nil);
  } else if ([@"setColorScheme" isEqualToString:call.method]) {
    // Unset colors arrive as NSNull from the method channel.
    [Gleap setColorScheme:GleapStringArg(arguments[@"colorScheme"])
        lightBackgroundColor:GleapStringArg(arguments[@"lightBackgroundColor"])
         darkBackgroundColor:GleapStringArg(arguments[@"darkBackgroundColor"])];
    result(nil);
  } else if ([@"setCaptureEnabled" isEqualToString:call.method]) {
    [Gleap setCaptureEnabled:GleapBoolArg(arguments[@"enabled"], NO)];
    result(nil);
  } else if ([@"setRemoteLogCollectionEnabled" isEqualToString:call.method]) {
    [Gleap setRemoteLogCollectionEnabled:GleapBoolArg(arguments[@"enabled"], NO)];
    result(nil);
  } else if ([@"registerAgentTool" isEqualToString:call.method]) {
    NSString *toolName = GleapStringArg(arguments[@"name"]);
    if (toolName == nil || toolName.length == 0) {
      result(nil);
      return;
    }
    __weak typeof(self) weakSelf = self;
    [Gleap registerAgentTool:toolName
                     handler:^(NSDictionary *params,
                               GleapAgentToolCompletion completion) {
      dispatch_async(dispatch_get_main_queue(), ^{
        FlutterMethodChannel *channel = [weakSelf activeMethodChannel];
        if (channel == nil) {
          completion(@"Tool execution failed: bridge error.");
          return;
        }

        [channel invokeMethod:@"agentToolExecution"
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
    NSString *key = GleapStringArg(arguments[@"key"]);
    if (key != nil) {
      id value = arguments[@"value"];
      if (value == [NSNull null]) {
        value = nil;
      }
      [Gleap setTicketAttributeWithKey:key value:value];
    }
    result(nil);
  } else if ([@"unsetTicketAttribute" isEqualToString:call.method]) {
    NSString *key = GleapStringArg(arguments[@"key"]);
    if (key != nil) {
      [Gleap unsetTicketAttributeWithKey:key];
    }
    result(nil);
  } else if ([@"clearTicketAttributes" isEqualToString:call.method]) {
    [Gleap clearTicketAttributes];
    result(nil);
  } else {
    result(FlutterMethodNotImplemented);
  }
}

@end
