@JS()
library gleap;

import 'dart:js_interop';

/// The global `window.Gleap` instance, or `null` when the script is not loaded.
@JS('window.Gleap')
external JSAny? get gleapInstance;

@JS('window.Gleap.initialize')
external void initialize(JSString token);

@JS('window.Gleap.initialize')
external void initializeWithOptions(JSString token, JSAny options);

@JS('window.Gleap.identify')
external void identify(
  JSString userId,
  JSString? userData,
  JSString? userHash,
);

@JS('window.Gleap.updateContact')
external void updateContact(JSAny? customerData);

@JS('window.Gleap.clearIdentity')
external void clearIdentity();

@JS('window.Gleap.setUserJwt')
external JSPromise<JSAny?> setUserJwt(JSString token);

@JS('window.Gleap.setUserJwtProvider')
external void setUserJwtProvider(JSFunction? provider);

@JS('window.Gleap.setSessionDuration')
external void setSessionDuration(JSNumber milliseconds);

@JS('window.Gleap.setAuthTokens')
external JSPromise<JSAny?> setAuthTokens(JSAny tokens);

@JS('window.Gleap.attachCustomData')
external void attachCustomData(JSString customData);

@JS('window.Gleap.preFillForm')
external void preFillForm(JSString formData);

@JS('window.Gleap.setCustomData')
external void setCustomData(JSString key, JSString value);

@JS('window.Gleap.removeCustomData')
external void removeCustomData(JSString key);

@JS('window.Gleap.clearCustomData')
external void clearCustomData();

/// Registers a custom action callback on the JavaScript SDK.
@JS('window.Gleap.registerCustomAction')
external void registerCustomAction(JSFunction callbackHandler);

@JS('window.Gleap.on')
external void registerEvents(JSString name, JSFunction callbackHandler);

@JS('window.Gleap.trackEvent')
external void trackEvent(JSString event, JSString? data);

@JS('window.Gleap.sendSilentCrashReport')
external void sendSilentCrashReport(
  JSString description,
  JSString severity,
  JSString excludeData,
);

@JS('window.Gleap.open')
external void open();

@JS('window.Gleap.close')
external void close();

@JS('window.Gleap.startFeedbackFlow')
external void startFeedbackFlow(JSString flow, JSBoolean showBackButton);

@JS('window.Gleap.startConversation')
external void startConversation(JSBoolean showBackButton);

@JS('window.Gleap.setLanguage')
external void setLanguage(JSString language);

@JS('window.Gleap.isOpened')
external JSBoolean isOpened();

@JS('window.Gleap.setFrameUrl')
external void setFrameUrl(JSString url);

@JS('window.Gleap.setApiUrl')
external void setApiUrl(JSString url);

@JS('window.Gleap.setRegion')
external void setRegion(JSString region);

@JS('window.Gleap.setWSApiUrl')
external void setWSApiUrl(JSString url);

@JS('window.Gleap.setRealtimeHost')
external void setRealtimeHost(JSString host);

@JS('window.Gleap.setBannerUrl')
external void setBannerUrl(JSString url);

@JS('window.Gleap.setModalUrl')
external void setModalUrl(JSString url);

@JS('window.Gleap.log')
external void log(JSString message, JSString? logLevel);

@JS('window.Gleap.disableConsoleLogOverwrite')
external void disableConsoleLog();

/// Attaches external network logs (a JS array or JSON string) to the JS SDK.
@JS('window.Gleap.attachNetworkLogs')
external void attachNetworkLogs(JSAny networkLogs);

@JS('window.Gleap.startNetworkLogger')
external void startNetworkLogger();

/// Stops the JavaScript SDK's network logger when supported.
@JS('window.Gleap.stopNetworkLogger')
external void stopNetworkLogger();

@JS('window.Gleap.showFeedbackButton')
external void showFeedbackButton(JSBoolean visible);

@JS('window.Gleap.openChecklists')
external void openChecklists(JSBoolean showBackButton);

@JS('window.Gleap.openChecklist')
external void openChecklist(JSString checklistId, JSBoolean showBackButton);

@JS('window.Gleap.startChecklist')
external void startChecklist(JSString outboundId, JSBoolean showBackButton);

@JS('window.Gleap.openNews')
external void openNews(JSBoolean showBackButton);

@JS('window.Gleap.openNewsArticle')
external void openNewsArticle(JSString articleId, JSBoolean showBackButton);

@JS('window.Gleap.openFeatureRequests')
external void openFeatureRequests(JSBoolean showBackButton);

@JS('window.Gleap.openHelpCenter')
external void openHelpCenter(JSBoolean showBackButton);

@JS('window.Gleap.openHelpCenterArticle')
external void openHelpCenterArticle(
    JSString articleId, JSBoolean showBackButton);

@JS('window.Gleap.askAI')
external void askAI(JSString question, JSBoolean showBackButton);

@JS('window.Gleap.openHelpCenterCollection')
external void openHelpCenterCollection(
    JSString collectionId, JSBoolean showBackButton);

@JS('window.Gleap.searchHelpCenter')
external void searchHelpCenter(JSString term, JSBoolean showBackButton);

@JS('window.Gleap.isUserIdentified')
external JSBoolean isUserIdentified();

@JS('window.Gleap.getIdentity')
external JSAny? getIdentity();

@JS('window.Gleap.showSurvey')
external void showSurvey(JSString surveyId, JSString format);

@JS('window.Gleap.setTags')
external void setTags(JSArray tags);

@JS('window.Gleap.setDisableInAppNotifications')
external void setDisableInAppNotifications(JSBoolean disable);

@JS('JSON.stringify')
external JSString stringify(JSAny obj);

@JS('window.Gleap.setNetworkLogsBlacklist')
external void setNetworkLogsBlacklist(JSArray networkLogBlacklist);

@JS('window.Gleap.setNetworkLogPropsToIgnore')
external void setNetworkLogPropsToIgnore(JSArray filters);

@JS('window.Gleap.setEnvDataPropsToIgnore')
external void setEnvDataPropsToIgnore(JSArray propsToIgnore);

@JS('window.Gleap.setDisableEnvData')
external void setDisableEnvData(JSBoolean disable);

@JS('window.Gleap.setColorScheme')
external void setColorScheme(JSString colorScheme, JSObject options);

@JS('window.Gleap.setCaptureEnabled')
external void setCaptureEnabled(JSBoolean enabled);

@JS('window.Gleap.setRemoteLogCollectionEnabled')
external void setRemoteLogCollectionEnabled(JSBoolean enabled);

@JS('window.Gleap.registerAgentTool')
external void registerAgentTool(JSString name, JSFunction handler);

@JS('window.Gleap.setTicketAttribute')
external void setTicketAttribute(JSString key, JSAny? value);

@JS('window.Gleap.unsetTicketAttribute')
external void unsetTicketAttribute(JSString key);

@JS('window.Gleap.clearTicketAttributes')
external void clearTicketAttributes();

@JS('window.Gleap.startBot')
external void startBot(JSString botId, JSBoolean showBackButton);

@JS('window.Gleap.openConversation')
external void openConversation(JSString shareToken);

@JS('window.Gleap.openConversations')
external void openConversations();

@JS('window.Gleap.startClassicForm')
external void startClassicForm(JSString formId, JSBoolean showBackButton);
