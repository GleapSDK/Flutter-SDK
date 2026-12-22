import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
// ignore: library_prefixes
import 'package:gleap_sdk/helpers/gleap_js_sdk_helper.dart' as GleapJsSdkHelper;

class GleapSdkWeb {
  MethodChannel? _channel;

  /// Network logs that could not be handed to the JavaScript SDK yet (it
  /// was not loaded); applied once it reports `initialized`.
  static List<dynamic>? _pendingNetworkLogs;
  static bool _eventsRegistered = false;

  static bool _applyNetworkLogs(List<dynamic> networkLogs) {
    try {
      final JSAny? jsLogs = networkLogs.jsify();
      if (jsLogs == null) {
        return false;
      }
      GleapJsSdkHelper.attachNetworkLogs(jsLogs);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Object? _decodeJsData(JSAny? data) {
    if (data == null) {
      return null;
    }
    try {
      final String stringified = GleapJsSdkHelper.stringify(data).toDart;
      return jsonDecode(stringified);
    } catch (_) {
      return null;
    }
  }

  /// startNetworkLogging was called before the JavaScript SDK had loaded
  /// (with a loader snippet that doesn't queue startNetworkLogger); the
  /// network logger is started once it reports `initialized`.
  static bool _pendingStartNetworkLogger = false;

  static bool _startNetworkLogger() {
    try {
      GleapJsSdkHelper.startNetworkLogger();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// setCaptureEnabled / setRemoteLogCollectionEnabled called before the
  /// JavaScript SDK had loaded (or on a JavaScript SDK without them); applied
  /// once it reports `initialized`, so a switch set early is not lost.
  static bool? _pendingCaptureEnabled;
  static bool? _pendingRemoteLogCollectionEnabled;

  static bool _applyCaptureEnabled(bool enabled) {
    try {
      GleapJsSdkHelper.setCaptureEnabled(enabled.toJS);
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool _applyRemoteLogCollectionEnabled(bool enabled) {
    try {
      GleapJsSdkHelper.setRemoteLogCollectionEnabled(enabled.toJS);
      return true;
    } catch (_) {
      return false;
    }
  }

  static void registerWith(Registrar registrar) {
    final MethodChannel channel = MethodChannel(
      'gleap_sdk',
      const StandardMethodCodec(),
      registrar,
    );

    final pluginInstance = GleapSdkWeb();
    pluginInstance._channel = channel;
    channel.setMethodCallHandler(pluginInstance.handleMethodCall);

    registerEvents(channel);
  }

  /// Registers event listeners on `window.Gleap` when the JS SDK is loaded.
  static void registerEvents(MethodChannel channel) {
    if (GleapJsSdkHelper.gleapInstance == null) {
      return;
    }

    try {
      void open(JSAny? data) {
        // Fire-and-forget notification from the JS SDK callback.
        unawaited(channel.invokeMethod('widgetOpened'));
      }
      GleapJsSdkHelper.registerEvents('open'.toJS, open.toJS);

      void close(JSAny? data) {
        // Fire-and-forget notification from the JS SDK callback.
        unawaited(channel.invokeMethod('widgetClosed'));
      }
      GleapJsSdkHelper.registerEvents('close'.toJS, close.toJS);

      void feedbackSent(JSAny? data) {
        // Fire-and-forget notification from the JS SDK callback.
        unawaited(channel.invokeMethod('feedbackSent'));
      }
      GleapJsSdkHelper.registerEvents('feedback-sent'.toJS, feedbackSent.toJS);

      void outboundSent(JSAny? data) {
        // Fire-and-forget notification from the JS SDK callback.
        unawaited(channel.invokeMethod('outboundSent'));
      }
      GleapJsSdkHelper.registerEvents('outbound-sent'.toJS, outboundSent.toJS);

      void errorWhileSending(JSAny? data) {
        // Fire-and-forget notification from the JS SDK callback.
        unawaited(channel.invokeMethod('feedbackSendingFailed'));
      }
      GleapJsSdkHelper.registerEvents(
        'error-while-sending'.toJS,
        errorWhileSending.toJS,
      );

      void initialized(JSAny? data) {
        final List<dynamic>? pendingNetworkLogs = _pendingNetworkLogs;
        if (pendingNetworkLogs != null &&
            _applyNetworkLogs(pendingNetworkLogs)) {
          _pendingNetworkLogs = null;
        }

        if (_pendingStartNetworkLogger && _startNetworkLogger()) {
          _pendingStartNetworkLogger = false;
        }

        final bool? pendingCaptureEnabled = _pendingCaptureEnabled;
        if (pendingCaptureEnabled != null &&
            _applyCaptureEnabled(pendingCaptureEnabled)) {
          _pendingCaptureEnabled = null;
        }

        final bool? pendingRemoteLogCollectionEnabled =
            _pendingRemoteLogCollectionEnabled;
        if (pendingRemoteLogCollectionEnabled != null &&
            _applyRemoteLogCollectionEnabled(
              pendingRemoteLogCollectionEnabled,
            )) {
          _pendingRemoteLogCollectionEnabled = null;
        }

        // Fire-and-forget notification from the JS SDK callback.
        unawaited(channel.invokeMethod('initialized'));
      }
      GleapJsSdkHelper.registerEvents('initialized'.toJS, initialized.toJS);

      void feedbackFlowStarted(JSAny? data) {
        // Fire-and-forget notification from the JS SDK callback.
        unawaited(
          channel.invokeMethod('feedbackFlowStarted', _decodeJsData(data)),
        );
      }
      GleapJsSdkHelper.registerEvents(
        'flow-started'.toJS,
        feedbackFlowStarted.toJS,
      );

      void customActionCalled(JSAny? data) {
        final Object? parsed = _decodeJsData(data);
        if (parsed is! Map<Object?, Object?>) {
          return;
        }

        // Fire-and-forget notification from the JS SDK callback.
        unawaited(
          channel.invokeMethod(
            'customActionTriggered',
            <String, dynamic>{'name': parsed['name']},
          ),
        );
      }
      GleapJsSdkHelper.registerCustomAction(customActionCalled.toJS);

      void registerPushMessageGroup(JSAny? data) {
        // Fire-and-forget notification from the JS SDK callback.
        unawaited(
          channel.invokeMethod(
            'registerPushMessageGroup',
            _decodeJsData(data),
          ),
        );
      }
      GleapJsSdkHelper.registerEvents(
        'register-pushmessage-group'.toJS,
        registerPushMessageGroup.toJS,
      );

      void unregisterPushMessageGroup(JSAny? data) {
        // Fire-and-forget notification from the JS SDK callback.
        unawaited(
          channel.invokeMethod(
            'unregisterPushMessageGroup',
            _decodeJsData(data),
          ),
        );
      }
      GleapJsSdkHelper.registerEvents(
        'unregister-pushmessage-group'.toJS,
        unregisterPushMessageGroup.toJS,
      );

      void toolExecution(JSAny? data) {
        // A JSON string on web, where Android and iOS deliver a map: apps
        // already decode it.
        final String? json =
            data == null ? null : GleapJsSdkHelper.stringify(data).toDart;

        // Fire-and-forget notification from the JS SDK callback.
        unawaited(channel.invokeMethod('toolExecution', json));
      }
      GleapJsSdkHelper.registerEvents(
        'tool-execution'.toJS,
        toolExecution.toJS,
      );

      _eventsRegistered = true;
    } catch (_) {}
  }

  Future<dynamic> handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'initialize':
        return initialize(
          projectId: call.arguments['projectId'] ?? call.arguments['token'],
        );

      case 'identify':
      case 'identifyContact':
        return identify(
          userId: call.arguments['userId'],
          userProperties: call.arguments['userProperties'],
          userHash: call.arguments['userHash'],
        );

      case 'updateContact':
        return updateContact(userProperties: call.arguments['userProperties']);

      case 'clearIdentity':
        return clearIdentity();

      case 'setUserJwt':
        return setUserJwt(token: call.arguments['token']);

      case 'setSessionDuration':
        return setSessionDuration(
          milliseconds: call.arguments['milliseconds'],
        );

      case 'setUserJwtProviderEnabled':
        return setUserJwtProviderEnabled(
          enabled: call.arguments['enabled'] == true,
        );

      case 'setAuthTokens':
        return setAuthTokens(tokens: call.arguments['tokens']);

      case 'attachCustomData':
        return attachCustomData(
          customData: call.arguments['customData'],
        );

      case 'preFillForm':
        return preFillForm(
          formData: call.arguments['formData'],
        );

      case 'setCustomData':
        return setCustomData(
          key: call.arguments['key'],
          value: call.arguments['value'],
        );

      case 'removeCustomDataForKey':
        return removeCustomData(key: call.arguments['key']);

      case 'clearCustomData':
        return clearCustomData();

      case 'trackEvent':
        return trackEvent(
          name: call.arguments['name'],
          data: call.arguments['data'],
        );

      case 'trackPage':
        return trackEvent(name: "pageView", data: <String, dynamic>{
          'page': call.arguments['pageName'],
        });

      case 'sendSilentCrashReport':
        return sendSilentCrashReport(
          description: call.arguments['description'],
          severity: call.arguments['severity'],
          excludeData: call.arguments['excludeData'],
        );
      case 'openWidget':
        return openWidget();

      case 'closeWidget':
        return closeWidget();

      case 'startFeedbackFlow':
        return startFeedbackFlow(
          action: call.arguments['action'],
          showBackButton: call.arguments['showBackButton'],
        );

      case 'startConversation':
        return startConversation(
          showBackButton: call.arguments['showBackButton'] ?? true,
        );

      case 'setLanguage':
        return setLanguage(language: call.arguments['language']);

      case 'isOpened':
        return isOpened();

      case 'setFrameUrl':
        return setFrameUrl(url: call.arguments['url']);

      case 'setApiUrl':
        return setApiUrl(url: call.arguments['url']);

      case 'setRegion':
        return setRegion(region: call.arguments['region']);

      case 'setWSApiUrl':
        return setWSApiUrl(url: call.arguments['url']);

      case 'setRealtimeHost':
        return setRealtimeHost(host: call.arguments['host']);

      case 'setBannerUrl':
        return setBannerUrl(url: call.arguments['url']);

      case 'setModalUrl':
        return setModalUrl(url: call.arguments['url']);

      case 'log':
        return log(
          message: call.arguments['message'],
          logLevel: call.arguments['logLevel'],
        );
      case 'disableConsoleLog':
        return disableConsoleLog();

      case 'attachNetworkLogs':
        return attachNetworkLogs(networkLogs: call.arguments['networkLogs']);

      case 'startNetworkLogging':
        return startNetworkLogging();

      case 'stopNetworkLogging':
        return stopNetworkLogging();

      case 'showFeedbackButton':
        return showFeedbackButton(visible: call.arguments['visible']);

      case 'openChecklists':
        return openChecklists(showBackButton: call.arguments['showBackButton']);

      case 'openChecklist':
        return openChecklist(
            checklistId: call.arguments['checklistId'],
            showBackButton: call.arguments['showBackButton']);

      case 'startChecklist':
        return startChecklist(
            outboundId: call.arguments['outboundId'],
            showBackButton: call.arguments['showBackButton']);

      case 'openNews':
        return openNews(showBackButton: call.arguments['showBackButton']);

      case 'openNewsArticle':
        return openNewsArticle(
            articleId: call.arguments['articleId'],
            showBackButton: call.arguments['showBackButton']);

      case 'openHelpCenter':
        return openHelpCenter(showBackButton: call.arguments['showBackButton']);

      case 'openHelpCenterArticle':
        return openHelpCenterArticle(
            articleId: call.arguments['articleId'],
            showBackButton: call.arguments['showBackButton']);

      case 'askAI':
        return askAI(
            question: call.arguments['question'],
            showBackButton: call.arguments['showBackButton']);

      case 'openHelpCenterCollection':
        return openHelpCenterCollection(
            collectionId: call.arguments['collectionId'],
            showBackButton: call.arguments['showBackButton']);

      case 'searchHelpCenter':
        return searchHelpCenter(
            term: call.arguments['term'],
            showBackButton: call.arguments['showBackButton']);

      case 'openFeatureRequests':
        return openFeatureRequests(
            showBackButton: call.arguments['showBackButton']);

      case 'isUserIdentified':
        return isUserIdentified();

      case 'getIdentity':
        return getIdentity();

      case 'showSurvey':
        return showSurvey(
          surveyId: call.arguments['surveyId'],
          format: call.arguments['format'],
        );

      case 'setTags':
        return setTags(tags: call.arguments['tags']);

      case 'setDisableInAppNotifications':
        return setDisableInAppNotifications(
          disable: call.arguments['disable'],
        );

      case 'setNotificationContainerOffset':
        return setNotificationContainerOffset(
          x: call.arguments['x'],
          y: call.arguments['y'],
        );

      case 'setNetworkLogsBlacklist':
        return setNetworkLogsBlacklist(
          networkLogBlacklist: call.arguments['blacklist'],
        );

      case 'setNetworkLogPropsToIgnore':
        return setNetworkLogPropsToIgnore(
          filters: call.arguments['networkLogPropsToIgnore'],
        );

      case 'setEnvDataPropsToIgnore':
        return setEnvDataPropsToIgnore(
          propsToIgnore: call.arguments['envDataPropsToIgnore'],
        );

      case 'setDisableEnvData':
        return setDisableEnvData(
          disable: call.arguments['disable'],
        );

      case 'setColorScheme':
        return setColorScheme(
          colorScheme: call.arguments['colorScheme'],
          lightBackgroundColor: call.arguments['lightBackgroundColor'],
          darkBackgroundColor: call.arguments['darkBackgroundColor'],
        );

      case 'setCaptureEnabled':
        return setCaptureEnabled(enabled: call.arguments['enabled'] == true);

      case 'setRemoteLogCollectionEnabled':
        return setRemoteLogCollectionEnabled(
          enabled: call.arguments['enabled'] == true,
        );

      case 'registerAgentTool':
        return registerAgentTool(name: call.arguments['name']);

      case 'setTicketAttribute':
        return setTicketAttribute(
          key: call.arguments['key'],
          value: call.arguments['value'],
        );

      case 'unsetTicketAttribute':
        return unsetTicketAttribute(key: call.arguments['key']);

      case 'clearTicketAttributes':
        return clearTicketAttributes();

      case 'startBot':
        return startBot(
          botId: call.arguments['botId'],
          showBackButton: call.arguments['showBackButton'] ?? true,
        );

      case 'openConversation':
        return openConversation(shareToken: call.arguments['shareToken']);

      case 'openConversations':
        return openConversations();

      case 'openProtectedFileFromUrl':
        return openProtectedFileFromUrl(url: call.arguments['url']);

      case 'startClassicForm':
        return startClassicForm(
          formId: call.arguments['formId'],
          showBackButton: call.arguments['showBackButton'] ?? true,
        );

      default:
        throw PlatformException(
          code: 'Unimplemented',
          details: 'gleap_sdk for web doesn\'t implement \'${call.method}\'',
        );
    }
  }

  // projectId: the Project ID (formerly the SDK key) for the JavaScript SDK's
  // Gleap.initialize.
  Future<void> initialize({required String projectId}) async {
    if (!_eventsRegistered && _channel != null) {
      registerEvents(_channel!);
    }
    if (_sessionDuration > 0) {
      GleapJsSdkHelper.initializeWithOptions(
        projectId.toJS,
        {'sessionDuration': _sessionDuration}.jsify()!,
      );
    } else {
      GleapJsSdkHelper.initialize(projectId.toJS);
    }
  }

  /// Identifies the contact on the JavaScript SDK.
  Future<void> identify({
    required String userId,
    dynamic userProperties,
    String? userHash,
  }) async {
    final JSString? encodedProperties =
        userProperties == null ? null : jsonEncode(userProperties).toJS;

    GleapJsSdkHelper.identify(
      userId.toJS,
      encodedProperties,
      userHash?.toJS,
    );
  }

  /// Updates the current contact on the JavaScript SDK.
  Future<void> updateContact({dynamic userProperties}) async {
    if (userProperties == null) {
      return;
    }
    final String stringifiedHashMap = jsonEncode(userProperties);

    GleapJsSdkHelper.updateContact(stringifiedHashMap.toJS);
  }

  Future<void> clearIdentity() async {
    GleapJsSdkHelper.clearIdentity();
  }

  // Customer identity: the JavaScript SDK does the work (and keeps the
  // provider's rules). A JavaScript SDK without these methods logs a warning.
  Future<void> setUserJwt({required String token}) async {
    try {
      await GleapJsSdkHelper.setUserJwt(token.toJS).toDart;
    } catch (error) {
      debugPrint('Gleap: setUserJwt needs a JavaScript SDK that includes it ($error).');
    }
  }

  // Stored for initialize (the JavaScript SDK takes it as an initialize
  // option) and handed to Gleap.setSessionDuration, which applies it to a
  // running session. An older JavaScript SDK without the setter only gets it
  // with initialize.
  int _sessionDuration = 0;

  Future<void> setSessionDuration({required int milliseconds}) async {
    _sessionDuration = milliseconds;
    try {
      GleapJsSdkHelper.setSessionDuration(milliseconds.toJS);
    } catch (error) {
      debugPrint(
          'Gleap: setSessionDuration after initialize needs a JavaScript SDK that includes it ($error).');
    }
  }

  Future<void> setUserJwtProviderEnabled({required bool enabled}) async {
    try {
      if (!enabled) {
        GleapJsSdkHelper.setUserJwtProvider(null);
        return;
      }
      // The provider runs on the app side of the method channel
      // (Gleap.setUserJwtProvider), like agent tools.
      JSPromise<JSString?> provider() {
        final Future<JSString?> request = () async {
          final dynamic token = await _channel?.invokeMethod('requestUserJwt');
          return token is String && token.isNotEmpty ? token.toJS : null;
        }();
        return request.toJS;
      }

      GleapJsSdkHelper.setUserJwtProvider(provider.toJS);
    } catch (error) {
      debugPrint(
          'Gleap: setUserJwtProvider needs a JavaScript SDK that includes it ($error).');
    }
  }

  Future<void> setAuthTokens({required dynamic tokens}) async {
    try {
      final JSAny? jsTokens = (tokens as Object?)?.jsify();
      if (jsTokens == null) {
        return;
      }
      await GleapJsSdkHelper.setAuthTokens(jsTokens).toDart;
    } catch (error) {
      debugPrint('Gleap: setAuthTokens needs a JavaScript SDK that includes it ($error).');
    }
  }

  Future<void> preFillForm({required dynamic formData}) async {
    String stringifiedHashMap = jsonEncode(formData);

    GleapJsSdkHelper.preFillForm(stringifiedHashMap.toJS);
  }

  Future<void> attachCustomData({required dynamic customData}) async {
    String stringifiedHashMap = jsonEncode(customData);

    GleapJsSdkHelper.attachCustomData(stringifiedHashMap.toJS);
  }

  Future<void> setCustomData({
    required String key,
    required String value,
  }) async {
    GleapJsSdkHelper.setCustomData(key.toJS, value.toJS);
  }

  Future<void> removeCustomData({required String key}) async {
    GleapJsSdkHelper.removeCustomData(key.toJS);
  }

  Future<void> clearCustomData() async {
    GleapJsSdkHelper.clearCustomData();
  }

  Future<void> trackEvent({
    required String name,
    dynamic data,
  }) async {
    String stringifiedHashMap = jsonEncode(data);

    GleapJsSdkHelper.trackEvent(name.toJS, stringifiedHashMap.toJS);
  }

  Future<void> sendSilentCrashReport({
    required String description,
    required String severity,
    dynamic excludeData = const {},
  }) async {
    String stringifiedHashMap = jsonEncode(excludeData);

    GleapJsSdkHelper.sendSilentCrashReport(
      description.toJS,
      severity.toJS,
      stringifiedHashMap.toJS,
    );
  }

  Future<void> openWidget() async {
    GleapJsSdkHelper.open();
  }

  Future<void> closeWidget() async {
    GleapJsSdkHelper.close();
  }

  Future<void> startFeedbackFlow({
    required String action,
    required bool showBackButton,
  }) async {
    GleapJsSdkHelper.startFeedbackFlow(action.toJS, showBackButton.toJS);
  }

  Future<void> startConversation({required bool showBackButton}) async {
    GleapJsSdkHelper.startConversation(showBackButton.toJS);
  }

  Future<void> setLanguage({required String language}) async {
    GleapJsSdkHelper.setLanguage(language.toJS);
  }

  Future<bool> isOpened() async {
    return GleapJsSdkHelper.isOpened().toDart;
  }

  Future<void> setFrameUrl({required String url}) async {
    GleapJsSdkHelper.setFrameUrl(url.toJS);
  }

  Future<void> setApiUrl({required String url}) async {
    GleapJsSdkHelper.setApiUrl(url.toJS);
  }

  Future<void> setRegion({required String region}) async {
    GleapJsSdkHelper.setRegion(region.toJS);
  }

  Future<void> setWSApiUrl({required String url}) async {
    GleapJsSdkHelper.setWSApiUrl(url.toJS);
  }

  Future<void> setRealtimeHost({required String host}) async {
    GleapJsSdkHelper.setRealtimeHost(host.toJS);
  }

  Future<void> setBannerUrl({required String url}) async {
    GleapJsSdkHelper.setBannerUrl(url.toJS);
  }

  Future<void> setModalUrl({required String url}) async {
    GleapJsSdkHelper.setModalUrl(url.toJS);
  }

  Future<void> log({required String message, String? logLevel}) async {
    GleapJsSdkHelper.log(message.toJS, logLevel?.toJS);
  }

  Future<void> disableConsoleLog() async {
    GleapJsSdkHelper.disableConsoleLog();
  }

  /// Replaces the network logs attached to the JavaScript SDK (the complete
  /// list is sent every time). Never throws: before the JavaScript SDK has
  /// loaded, the list is kept and applied once it is initialized.
  Future<void> attachNetworkLogs({
    required List<dynamic>? networkLogs,
  }) async {
    try {
      final List<dynamic> logs =
          List<dynamic>.of(networkLogs ?? const <dynamic>[]);
      _pendingNetworkLogs = _applyNetworkLogs(logs) ? null : logs;
    } catch (_) {}
  }

  /// Starts the JavaScript SDK's network logger (fetch and XMLHttpRequest).
  /// Never throws: before the JavaScript SDK has loaded, it is started once
  /// it is initialized.
  Future<void> startNetworkLogging() async {
    _pendingStartNetworkLogger = !_startNetworkLogger();
  }

  /// Stops the JavaScript SDK's network logger when supported and drops any
  /// pending start. Requests logged from Dart are stopped on the Dart side
  /// (see Gleap.stopNetworkLogging).
  Future<void> stopNetworkLogging() async {
    _pendingStartNetworkLogger = false;
    try {
      GleapJsSdkHelper.stopNetworkLogger();
    } catch (_) {
      // Older JavaScript SDKs do not expose stopNetworkLogger.
    }
  }

  Future<void> showFeedbackButton({required bool visible}) async {
    GleapJsSdkHelper.showFeedbackButton(visible.toJS);
  }

  Future<void> openChecklists({required bool showBackButton}) async {
    GleapJsSdkHelper.openChecklists(showBackButton.toJS);
  }

  Future<void> openChecklist({
    required String checklistId,
    required bool showBackButton,
  }) async {
    GleapJsSdkHelper.openChecklist(checklistId.toJS, showBackButton.toJS);
  }

  Future<void> startChecklist({
    required String outboundId,
    required bool showBackButton,
  }) async {
    GleapJsSdkHelper.startChecklist(outboundId.toJS, showBackButton.toJS);
  }

  Future<void> openNews({required bool showBackButton}) async {
    GleapJsSdkHelper.openNews(showBackButton.toJS);
  }

  Future<void> openNewsArticle({
    required String articleId,
    required bool showBackButton,
  }) async {
    GleapJsSdkHelper.openNewsArticle(articleId.toJS, showBackButton.toJS);
  }

  Future<void> openFeatureRequests({required bool showBackButton}) async {
    GleapJsSdkHelper.openFeatureRequests(showBackButton.toJS);
  }

  Future<void> openHelpCenter({required bool showBackButton}) async {
    GleapJsSdkHelper.openHelpCenter(showBackButton.toJS);
  }

  Future<void> openHelpCenterArticle({
    required String articleId,
    required bool showBackButton,
  }) async {
    GleapJsSdkHelper.openHelpCenterArticle(articleId.toJS, showBackButton.toJS);
  }

  Future<void> askAI({
    required String question,
    required bool showBackButton,
  }) async {
    GleapJsSdkHelper.askAI(question.toJS, showBackButton.toJS);
  }

  Future<void> openHelpCenterCollection({
    required String collectionId,
    required bool showBackButton,
  }) async {
    GleapJsSdkHelper.openHelpCenterCollection(
      collectionId.toJS,
      showBackButton.toJS,
    );
  }

  Future<void> searchHelpCenter({
    required String term,
    required bool showBackButton,
  }) async {
    GleapJsSdkHelper.searchHelpCenter(term.toJS, showBackButton.toJS);
  }

  Future<bool> isUserIdentified() async {
    return GleapJsSdkHelper.isUserIdentified().toDart;
  }

  Future<dynamic> getIdentity() async {
    final JSAny? identity = GleapJsSdkHelper.getIdentity();
    if (identity == null) return null;
    final String strifiedData = GleapJsSdkHelper.stringify(identity).toDart;

    return jsonDecode(strifiedData);
  }

  Future<void> showSurvey({
    required String surveyId,
    required String format,
  }) async {
    GleapJsSdkHelper.showSurvey(surveyId.toJS, format.toJS);
  }

  Future<void> setTags({required List<dynamic> tags}) async {
    GleapJsSdkHelper.setTags(tags.jsify() as JSArray);
  }

  Future<void> setDisableInAppNotifications({required bool disable}) async {
    GleapJsSdkHelper.setDisableInAppNotifications(disable.toJS);
  }

  Future<void> setNotificationContainerOffset({
    required num x,
    required num y,
  }) async {
    // Intentionally left blank – not supported in JS SDK.
  }

  Future<void> setNetworkLogsBlacklist({
    required List<dynamic> networkLogBlacklist,
  }) async {
    GleapJsSdkHelper.setNetworkLogsBlacklist(
            networkLogBlacklist.jsify() as JSArray);
  }

  Future<void> setNetworkLogPropsToIgnore({
    required List<dynamic> filters,
  }) async {
    GleapJsSdkHelper.setNetworkLogPropsToIgnore(filters.jsify() as JSArray);
  }

  Future<void> setEnvDataPropsToIgnore({
    required List<dynamic> propsToIgnore,
  }) async {
    GleapJsSdkHelper.setEnvDataPropsToIgnore(propsToIgnore.jsify() as JSArray);
  }

  Future<void> setDisableEnvData({required bool disable}) async {
    GleapJsSdkHelper.setDisableEnvData(disable.toJS);
  }

  Future<void> setColorScheme({
    required String colorScheme,
    String? lightBackgroundColor,
    String? darkBackgroundColor,
  }) async {
    // Unset colors are left out so the JS SDK falls back to the dashboard
    // setting / its defaults.
    final Map<String, String> options = <String, String>{
      if (lightBackgroundColor != null)
        'lightBackgroundColor': lightBackgroundColor,
      if (darkBackgroundColor != null)
        'darkBackgroundColor': darkBackgroundColor,
    };

    GleapJsSdkHelper.setColorScheme(
      colorScheme.toJS,
      options.jsify() as JSObject,
    );
  }

  /// Never throws: before the JavaScript SDK has loaded, the switch is kept
  /// and applied once it is initialized.
  Future<void> setCaptureEnabled({required bool enabled}) async {
    _pendingCaptureEnabled = _applyCaptureEnabled(enabled) ? null : enabled;
  }

  /// Never throws: before the JavaScript SDK has loaded, the switch is kept
  /// and applied once it is initialized.
  Future<void> setRemoteLogCollectionEnabled({required bool enabled}) async {
    _pendingRemoteLogCollectionEnabled =
        _applyRemoteLogCollectionEnabled(enabled) ? null : enabled;
  }

  Future<void> registerAgentTool({required String name}) async {
    // The JS SDK calls the handler with the tool params and awaits the
    // returned promise. The actual Dart handler runs on the app side of the
    // method channel (see Gleap._executeAgentTool), which always resolves
    // with a result string.
    JSPromise<JSAny?> handler(JSAny? params) {
      final Future<JSAny?> execution = () async {
        dynamic decodedParams = <String, dynamic>{};
        if (params != null) {
          try {
            decodedParams = jsonDecode(GleapJsSdkHelper.stringify(params).toDart);
          } catch (_) {}
        }

        final dynamic result = await _channel?.invokeMethod(
          'agentToolExecution',
          <String, dynamic>{
            'name': name,
            'params': decodedParams,
          },
        );

        return (result is String ? result : '').toJS;
      }();

      return execution.toJS;
    }

    GleapJsSdkHelper.registerAgentTool(name.toJS, handler.toJS);
  }

  Future<void> setTicketAttribute({
    required String key,
    required dynamic value,
  }) async {
    GleapJsSdkHelper.setTicketAttribute(key.toJS, (value as Object?)?.jsify());
  }

  Future<void> unsetTicketAttribute({required String key}) async {
    GleapJsSdkHelper.unsetTicketAttribute(key.toJS);
  }

  Future<void> clearTicketAttributes() async {
    GleapJsSdkHelper.clearTicketAttributes();
  }

  Future<void> startBot({
    required String botId,
    required bool showBackButton,
  }) async {
    GleapJsSdkHelper.startBot(botId.toJS, showBackButton.toJS);
  }

  Future<void> openConversation({required String shareToken}) async {
    GleapJsSdkHelper.openConversation(shareToken.toJS);
  }

  Future<void> openConversations() async {
    GleapJsSdkHelper.openConversations();
  }

  /// The JavaScript SDK opens `?gleapFile=` links on page load by itself.
  Future<bool> openProtectedFileFromUrl({required String url}) async {
    return false;
  }

  Future<void> startClassicForm({
    required String formId,
    required bool showBackButton,
  }) async {
    GleapJsSdkHelper.startClassicForm(formId.toJS, showBackButton.toJS);
  }
}
