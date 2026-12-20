// ignore_for_file: constant_identifier_names

import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gleap_sdk/helpers/gleap_identity_helper.dart';
import 'package:gleap_sdk/helpers/gleap_network_log_store.dart';
import 'package:gleap_sdk/models/callback_item_model/callback_item_model.dart';
import 'package:gleap_sdk/models/gleap_network_log_models/gleap_network_log_model/gleap_network_log_model.dart';
import 'package:gleap_sdk/models/gleap_user_property_model/gleap_user_property_model.dart';

export 'package:gleap_sdk/models/gleap_network_log_models/gleap_network_log_model/gleap_network_log_model.dart';
export 'package:gleap_sdk/models/gleap_network_log_models/gleap_network_request_model/gleap_network_request_model.dart';
export 'package:gleap_sdk/models/gleap_network_log_models/gleap_network_response_model/gleap_network_response_model.dart';
export 'package:gleap_sdk/widgets/gleap_banner_area.dart';
export 'package:gleap_sdk/helpers/gleap_identity_helper.dart' show GleapUserJwtProvider;

enum Severity { LOW, MEDIUM, HIGH }

String _getSeverityValue(Severity bugPriority) {
  switch (bugPriority) {
    case Severity.LOW:
      return "LOW";
    case Severity.MEDIUM:
      return "MEDIUM";
    case Severity.HIGH:
      return "HIGH";
  }
}

enum ActivationMethod { SHAKE, SCREENSHOT }

String _getActivationMethodValue(ActivationMethod activationMethod) {
  switch (activationMethod) {
    case ActivationMethod.SHAKE:
      return "SHAKE";
    case ActivationMethod.SCREENSHOT:
      return "SCREENSHOT";
  }
}

enum LogLevel { ERROR, WARNING, INFO }

String _getLogSevernityValue(LogLevel logSevernity) {
  switch (logSevernity) {
    case LogLevel.ERROR:
      return "ERROR";
    case LogLevel.WARNING:
      return "WARNING";
    case LogLevel.INFO:
      return "INFO";
  }
}

enum SurveyFormat { SURVEY_FULL, SURVEY }

String _getSurveyFormatValue(SurveyFormat surveyFormat) {
  switch (surveyFormat) {
    case SurveyFormat.SURVEY_FULL:
      return "survey_full";
    case SurveyFormat.SURVEY:
      return "survey";
  }
}

typedef GleapAgentToolHandler = FutureOr<dynamic> Function(dynamic params);

class Gleap {
  static const MethodChannel _channel = MethodChannel('gleap_sdk');
  static final List<CallbackItem> _callbackItems = <CallbackItem>[];
  static final Map<String, GleapAgentToolHandler> _registeredAgentTools =
      <String, GleapAgentToolHandler>{};
  static final GleapNetworkLogStore _networkLogStore = GleapNetworkLogStore(
    push: _pushNetworkLogs,
    canPush: _isSupportedPlatform,
  );

  static final ValueNotifier<double> _bannerHeight = ValueNotifier<double>(0);
  static GleapUserJwtProvider? _userJwtProvider;

  /// ### bannerHeight
  ///
  /// The space an inline banner takes at the top of the screen, in logical
  /// pixels from the top edge (it covers the status bar). 0 while no inline
  /// banner is shown; floating banners float above the app and stay at 0.
  /// [GleapBannerArea] uses it to keep the app below the banner.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS
  static ValueListenable<double> get bannerHeight => _bannerHeight;

  static bool _isSupportedPlatform() {
    return kIsWeb || io.Platform.isAndroid || io.Platform.isIOS;
  }

  static Future<void> _pushNetworkLogs(
    List<Map<String, dynamic>> networkLogs,
  ) async {
    try {
      await _channel.invokeMethod(
        'attachNetworkLogs',
        {
          'networkLogs': networkLogs,
        },
      );
    } catch (_) {}
  }

  static void _applyRemoteNetworkLogConfig(Object? arguments) {
    if (arguments is! Map<Object?, Object?>) {
      return;
    }

    final Object? rawProps = arguments['networkLogPropsToIgnore'];
    final Object? rawBlacklist = arguments['networkLogBlacklist'];
    _networkLogStore.setRemoteConfig(
      propsToIgnore: rawProps is Iterable<Object?> ? rawProps : null,
      blacklist: rawBlacklist is Iterable<Object?> ? rawBlacklist : null,
    );
  }

  static Future<String> _executeAgentTool(dynamic arguments) async {
    String name = '';
    try {
      if (arguments is! Map<Object?, Object?>) {
        return 'Tool execution failed: invalid arguments.';
      }
      final Object? rawName = arguments['name'];
      name = rawName is String ? rawName : '';
      Object? params = arguments['params'];
      if (params is String) {
        try {
          params = json.decode(params);
        } catch (_) {}
      }

      final GleapAgentToolHandler? handler = _registeredAgentTools[name];
      if (handler == null) {
        return "No handler registered for tool '$name' in the app. Register one via Gleap.registerAgentTool('$name', handler).";
      }

      final Object? handlerResult = await handler(params ?? <String, dynamic>{});
      String result = handlerResult is String
          ? handlerResult
          : jsonEncode(handlerResult ?? '');
      if (result.isEmpty) {
        result = 'The action completed without returning a result.';
      }
      return result;
    } catch (error) {
      return 'Tool execution failed: $error';
    }
  }

  static _initCallbackHandler() async {
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'agentToolExecution') {
        return await _executeAgentTool(call.arguments);
      }

      // Customer identity: the native SDK asks for a fresh identity token.
      if (call.method == 'requestUserJwt') {
        return await gleapAnswerUserJwtRequest(_userJwtProvider);
      }

      // Capture requests (Android, iOS): before the native SDK collects the
      // logs for a request, it asks for the network logs still buffered here
      // (pushed at most every 500 ms otherwise) and goes on once this
      // returns, after 500 ms at the latest.
      if (call.method == 'flushLogs') {
        await _networkLogStore.flushPending();
        return null;
      }

      if (call.method == 'bannerHeightChanged') {
        _setBannerHeight(call.arguments);
        return null;
      }

      if (call.method == 'networkLogConfigUpdated') {
        _applyRemoteNetworkLogConfig(call.arguments);
        return null;
      }

      if (call.method == 'feedbackWillBeSentCallback') {
        WidgetsBinding.instance.focusManager.primaryFocus?.unfocus();
      }

      final Object? rawArgs = call.arguments;
      final Object? customActionName =
          rawArgs is Map<Object?, Object?> ? rawArgs['name'] : null;
      final List<CallbackItem> callbackItem = _callbackItems
          .where(
            (CallbackItem element) =>
                element.callbackName == call.method ||
                (call.method == "customActionTriggered" &&
                    customActionName == element.callbackName),
          )
          .toList();

      if (callbackItem.isNotEmpty) {
        dynamic callbackArgs = call.arguments;
        if (!kIsWeb && io.Platform.isAndroid) {
          try {
            Map<String, dynamic> callbackArgsConverted = json.decode(
              callbackArgs.toString(),
            );

            callbackArgs = callbackArgsConverted;
          } catch (_) {}
        }

        CallbackItem currentCallback = callbackItem.first;

        if (currentCallback.takesArguments == false) {
          currentCallback.callbackHandler();
        } else {
          currentCallback.callbackHandler(callbackArgs);
        }
      }
    });
  }

  /// ### initialize
  ///
  /// Auto-configures the Gleap SDK from the remote config.
  ///
  /// ```dart
  /// await Gleap.initialize(projectId: 'YOUR_PROJECT_ID');
  /// ```
  ///
  /// **Params**
  ///
  /// [projectId] Your Project ID, found in the Gleap dashboard under
  /// Settings → Project → General (formerly "SDK key" / "API key").
  ///
  /// [token] Deprecated: the former name of [projectId] ("SDK key"). The value
  /// is the same and keeps working.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> initialize({
    String? projectId,
    @Deprecated('Use projectId. The value is the same.') String? token,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint('initialize is not available for current operating system');
      return;
    }

    final String? resolvedProjectId = gleapResolveProjectId(
      projectId: projectId,
      token: token,
    );
    if (resolvedProjectId == null) {
      throw ArgumentError('Gleap.initialize needs a projectId.');
    }

    _initCallbackHandler();

    await _channel.invokeMethod(
      'initialize',
      gleapInitializeArguments(resolvedProjectId),
    );

    if (!kIsWeb) {
      // A banner may already be shown, for example after a hot restart or
      // when the app gets a new Flutter engine: the native SDK only reports
      // changes.
      try {
        _setBannerHeight(await _channel.invokeMethod('getBannerHeight'));
      } catch (_) {}
    }
  }

  static void _setBannerHeight(dynamic height) {
    _bannerHeight.value =
        height is num ? math.max(0.0, height.toDouble()) : 0.0;
  }

  /// ### startFeedbackFlow
  ///
  /// Manually start the bug reporting workflow. This is used, when you use the activation method "NONE".
  ///
  /// [GleapNotInitialisedException] thrown when Gleap is not initialised
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  @Deprecated('Use startClassicForm instead')
  static Future<void> startFeedbackFlow({
    required String feedbackAction,
    bool showBackButton = true,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
          'startFeedbackFlow is not available for current operating system');
      return;
    }

    await _channel.invokeMethod(
      'startFeedbackFlow',
      {'action': feedbackAction, 'showBackButton': showBackButton},
    );
  }

  /// ### startClassicForm
  ///
  /// Manually start the feedback form workflow.
  ///
  /// [GleapNotInitialisedException] thrown when Gleap is not initialised
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> startClassicForm({
    required String formId,
    bool showBackButton = true,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
          'startClassicForm is not available for current operating system');
      return;
    }

    await _channel.invokeMethod(
      'startClassicForm',
      {'formId': formId, 'showBackButton': showBackButton},
    );
  }

  /// ### startConversation
  ///
  /// Manually start the conversation workflow.
  ///
  /// [GleapNotInitialisedException] thrown when Gleap is not initialised
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> startConversation({bool showBackButton = true}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
          'startConversation is not available for current operating system');
      return;
    }

    await _channel.invokeMethod(
      'startConversation',
      {'showBackButton': showBackButton},
    );
  }

  /// ### initialized
  ///
  /// Registers a callback that is called once the SDK is initialized
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static void initialized({
    required Function() callbackHandler,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'initialized is not available for current operating system',
      );
      return;
    }

    if (_callbackItems
        .where((CallbackItem element) => element.callbackName == 'initialized')
        .isNotEmpty) {
      debugPrint(
        'initialized is already registered.',
      );
      return;
    }

    _callbackItems.add(
      CallbackItem(
        callbackName: 'initialized',
        callbackHandler: callbackHandler,
        takesArguments: false,
      ),
    );
  }

  /// ### sendSilentCrashReport
  ///
  /// Send a silent bugreport in the background. Useful for automated ui tests.
  ///
  /// **Params**
  ///
  /// [description] Description of the bug
  ///
  /// [severity] Severity of the bug: [Severity.LOW], [Severity.MEDIUM] or [Severity.HIGH]
  ///
  /// [excludeData] Exclude data from the crash report
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> sendSilentCrashReport({
    required String description,
    required Severity severity,
    Map<String, dynamic> excludeData = const {},
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
          'sendSilentCrashReport is not available for current operating system');
      return;
    }

    String severityVal = _getSeverityValue(severity);

    await _channel.invokeMethod(
      'sendSilentCrashReport',
      {
        'description': description,
        'severity': severityVal,
        'excludeData': excludeData,
      },
    );
  }

  /// ### identify
  ///
  /// Deprecated: use [identifyContact] (same parameters). To sign in a user,
  /// use [setUserJwt].
  ///
  /// **Params**
  ///
  /// [userId] The user id.
  ///
  /// [userProperties] The user data.
  ///
  /// [userHash] Only for older integrations that pass a user hash (legacy);
  /// see https://docs.gleap.ai/en/articles/16752008-upgrade-to-identity-tokens
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  @Deprecated('Use identifyContact instead')
  static Future<void> identify({
    required String userId,
    GleapUserProperty? userProperties,
    String? userHash,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'identify is not available for current operating system',
      );
      return;
    }

    // The user hash goes along with or without user properties.
    await _channel.invokeMethod(
      'identify',
      gleapIdentifyArguments(
        userId: userId,
        userProperties: userProperties,
        userHash: userHash,
      ),
    );
  }

  /// ### identifyContact
  ///
  /// Identifies the user as an unsigned contact with [userId] and
  /// [userProperties]. To sign in a user, pass an identity token to
  /// [setUserJwt]; no separate identify call is needed then.
  ///
  /// **Params**
  ///
  /// [userId] The user id.
  ///
  /// [userProperties] The user data.
  ///
  /// [userHash] Only for older integrations that pass a user hash (legacy);
  /// they keep working. See
  /// https://docs.gleap.ai/en/articles/16752008-upgrade-to-identity-tokens
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> identifyContact({
    required String userId,
    GleapUserProperty? userProperties,
    String? userHash,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'identifyContact is not available for current operating system',
      );
      return;
    }

    // The user hash goes along with or without user properties.
    await _channel.invokeMethod(
      'identifyContact',
      gleapIdentifyArguments(
        userId: userId,
        userProperties: userProperties,
        userHash: userHash,
      ),
    );
  }

  /// ### updateContact
  ///
  /// Updates a session's user data.
  ///
  /// **Params**
  ///
  /// [userProperties] The updated user data.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> updateContact({
    required GleapUserProperty userProperties,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'updateContact is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'updateContact',
      {
        'userProperties': userProperties.toJson(),
      },
    );
  }

  /// ### setUserJwt
  ///
  /// Identifies the user with an identity token: an HS256 JWT your backend
  /// signs with an identity key (Settings → Security → Customer identity →
  /// Identity keys). No separate identify call is needed: its
  /// `userId` (or `user_id`) claim names the user and every other claim lands
  /// on the contact as signed data; no other contact field is sent. Call it
  /// after login and on every app start. The token is kept in memory only and
  /// sent again whenever it changes. A token that is not a JWT, has no user id
  /// or is longer than 4096 characters is refused with a log line and nothing
  /// is sent. Completes once the native SDK has the token. Call
  /// [clearIdentity] on logout. See
  /// https://docs.gleap.ai/en/articles/709-customer-identity
  ///
  /// **Params**
  ///
  /// [token] The identity token (JWT) from your backend.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> setUserJwt({required String token}) async {
    if (!_isSupportedPlatform()) {
      debugPrint('setUserJwt is not available for current operating system');
      return;
    }

    await _channel.invokeMethod('setUserJwt', {'token': token});
  }

  /// ### setSessionDuration
  ///
  /// Shortens how long a signed session stays signed. Sent with every
  /// identify; the project's maximum (Settings > Security) applies when yours
  /// is longer. Call it before [setUserJwt] (on web, before [initialize]).
  /// `0` or less goes back to the project's maximum.
  ///
  /// **Params**
  ///
  /// [milliseconds] The session duration in milliseconds.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> setSessionDuration({required int milliseconds}) async {
    if (!_isSupportedPlatform()) {
      debugPrint(
          'setSessionDuration is not available for current operating system');
      return;
    }

    await _channel.invokeMethod(
      'setSessionDuration',
      {'milliseconds': milliseconds < 0 ? 0 : milliseconds},
    );
  }

  /// ### setUserJwtProvider
  ///
  /// Sets the function that fetches a fresh identity token from your backend.
  /// Gleap calls it when the server answers that the token expired (and
  /// retries once with the new token), and before it renews the file access or
  /// sends the identify again when the token expires within 5 minutes, and
  /// (native SDKs 19.5.0, JavaScript SDK 19.6.0) to restore the signed session
  /// after an app restart or page reload. One
  /// call at a time; a call without an answer within 10 seconds counts as
  /// failed, and after a failure Gleap waits 30 seconds before it asks again.
  /// Return `null` (or throw) when fetching failed. `clearIdentity` keeps the
  /// provider; pass `null` to remove it.
  ///
  /// **Params**
  ///
  /// [provider] Returns the new token.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> setUserJwtProvider({
    required GleapUserJwtProvider? provider,
  }) async {
    if (!_isSupportedPlatform()) {
      debugPrint(
          'setUserJwtProvider is not available for current operating system');
      return;
    }

    _userJwtProvider = provider;
    // Answers the native token requests even before initialize, for example
    // when the native SDK was initialized natively, or after a hot restart.
    _initCallbackHandler();
    await _channel.invokeMethod(
      'setUserJwtProviderEnabled',
      {'enabled': provider != null},
    );
  }

  /// ### setAuthTokens
  ///
  /// Stores per-user tokens on the signed contact that your API tools may send
  /// to your backend on this user's behalf (`{{session.authTokens.<name>}}`).
  /// Each call replaces the named tokens; a `null` value removes one. Names
  /// start with a letter and use letters, digits, `_` and `-` (at most 40
  /// characters). Needs a signed identity ([setUserJwt]). Kept in memory only
  /// and sent again after the next signed identify on a new session;
  /// `clearIdentity` drops them.
  ///
  /// **Params**
  ///
  /// [tokens] The tokens by name.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> setAuthTokens({
    required Map<String, String?> tokens,
  }) async {
    if (!_isSupportedPlatform()) {
      debugPrint('setAuthTokens is not available for current operating system');
      return;
    }

    await _channel.invokeMethod('setAuthTokens', {'tokens': tokens});
  }

  /// ### clearIdentity
  ///
  /// Clears a user session, its identity token and auth tokens. Call it on
  /// logout. The JWT provider stays set.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> clearIdentity() async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint('clearIdentity is not available for current operating system');
      return;
    }

    await _channel.invokeMethod('clearIdentity');
  }

  /// ### setLanguage
  ///
  /// Set the language for the Gleap Report Flow. Otherwise the default language is used.
  /// Supported Languages "en", "es", "fr", "it", "de", "nl", "cz"
  ///
  /// **Params**
  ///
  /// [language] Country Code eg. "cz," "en", "de", "es", "nl"
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> setLanguage({required String language}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint('setLanguage is not available for current operating system');
      return;
    }

    await _channel.invokeMethod('setLanguage', {'language': language});
  }

  /// ### setActivationMethods
  ///
  /// Overwrite the activation methods on the fly.
  ///
  /// **Params**
  ///
  /// [activationMethods] An array of activation methods.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS
  static Future<void> setActivationMethods({
    required List<ActivationMethod> activationMethods,
  }) async {
    if (kIsWeb || (!io.Platform.isAndroid && !io.Platform.isIOS)) {
      debugPrint('setActivationMethods is not available for the web');
      return;
    }

    final List<String> activationMethodsVals = activationMethods
        .map((ActivationMethod activationMethod) =>
            _getActivationMethodValue(activationMethod))
        .toList();

    await _channel.invokeMethod(
      'setActivationMethods',
      {'activationMethods': activationMethodsVals},
    );
  }

  /// ### attachCustomData
  ///
  /// Attaches custom data, which can be viewed in the Gleap dashboard. New data will be merged with existing custom data.
  ///
  /// **Params**
  ///
  /// [customData] The data to attach to a bug report.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> attachCustomData({
    required Map<String, dynamic> customData,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
          'attachCustomData is not available for current operating system');
      return;
    }

    await _channel.invokeMethod(
      'attachCustomData',
      {'customData': customData},
    );
  }

  /// ### preFillForm
  ///
  /// Prefills a form with the given data.
  ///
  /// **Params**
  ///
  /// [formData] The data to prefill the form with.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> preFillForm({
    required Map<String, dynamic> formData,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint('preFillForm is not available for current operating system');
      return;
    }

    await _channel.invokeMethod(
      'preFillForm',
      {'formData': formData},
    );
  }

  /// ### setCustomData
  ///
  /// Attach one key value pair to existing custom data.
  ///
  /// **Params**
  ///
  /// [key] The key of the attribute
  ///
  /// [value] The value you want to add
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> setCustomData({
    required String key,
    required String value,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint('setCustomData is not available for current operating system');
      return;
    }

    await _channel.invokeMethod(
      'setCustomData',
      {
        'key': key,
        'value': value,
      },
    );
  }

  /// ### removeCustomDataForKey
  ///
  /// Removes one key from existing custom data.
  ///
  /// **Params**
  ///
  /// [key] The key of the attribute
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> removeCustomDataForKey({required String key}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
          'removeCustomDataForKey is not available for current operating system');
      return;
    }

    await _channel.invokeMethod(
      'removeCustomDataForKey',
      {
        'key': key,
      },
    );
  }

  /// ### clearCustomData
  ///
  /// Clears all custom data.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> clearCustomData() async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'clearCustomData is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('clearCustomData');
  }

  /// ### registerListener
  ///
  /// Register a custom action
  ///
  /// **Params**
  ///
  /// [actionName] The action which is listened to
  ///
  /// [callbackHandler] Is called when [actionName] is triggered
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static void registerListener({
    required String actionName,
    required Function(dynamic data) callbackHandler,
  }) {
    if (_callbackItems
        .where((CallbackItem element) => element.callbackName == actionName)
        .isNotEmpty) {
      debugPrint(
        '$actionName is already registered.',
      );
      return;
    }

    _callbackItems.add(
      CallbackItem(
        callbackName: actionName,
        callbackHandler: callbackHandler,
      ),
    );
  }

  /// ### logNetworkRequest
  ///
  /// Logs one network request (used by the Gleap http and dio
  /// interceptors). All logged requests share one buffer that keeps the
  /// newest 30 entries. Entries are redacted with the props and blacklist
  /// set through [setNetworkLogPropsToIgnore] / [setNetworkLogsBlacklist]
  /// (plus the always-on defaults: gleap.io / gleap.ai urls are dropped,
  /// credential headers are masked) and the complete list is handed to the
  /// native SDK at most every 500 ms. Ignored after [stopNetworkLogging]
  /// (until [startNetworkLogging]).
  ///
  /// Returns immediately and never throws, so it can't slow down or break
  /// the app's networking.
  ///
  /// **Params**
  ///
  /// [networkLog] The request: absolute url, method, start date, duration in
  /// ms, request / response headers and bodies. For a request that failed
  /// without a response set `success: false` and only
  /// `GleapNetworkResponse(errorText: ...)`.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static void logNetworkRequest(GleapNetworkLog networkLog) {
    try {
      _networkLogStore.add(networkLog.toJson());
    } catch (_) {}
  }

  /// ### attachNetworkLogs
  ///
  /// Replaces the logged network requests with [networkLogs] (the newest 30
  /// are kept) and hands them to the native SDK right away. The same
  /// redaction as for [logNetworkRequest] applies. To log requests one by
  /// one, use [logNetworkRequest]. Ignored after [stopNetworkLogging] (until
  /// [startNetworkLogging]).
  ///
  /// **Params**
  ///
  /// [networkLogs] List of GleapNetworkLog
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> attachNetworkLogs({
    required List<GleapNetworkLog> networkLogs,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'attachNetworkLogs is not available for current operating system',
      );
      return;
    }

    List<Map<String, dynamic>> jsonNetworkLogs = <Map<String, dynamic>>[];
    for (int i = 0; i < networkLogs.length; i++) {
      try {
        jsonNetworkLogs.add(networkLogs[i].toJson());
      } catch (_) {}
    }

    await _networkLogStore.replaceAll(jsonNetworkLogs);
  }

  /// ### startNetworkLogging
  ///
  /// Starts network logging, also when network logs are turned off in the
  /// Gleap dashboard, or resumes it after [stopNetworkLogging]. Without
  /// [startNetworkLogging] / [stopNetworkLogging] nothing changes: requests
  /// logged from Dart are attached and the native recording (iOS, web)
  /// follows the dashboard setting.
  ///
  /// - iOS: starts the native recording of every NSURLSession request of the
  ///   app (e.g. made by native plugins or `cupertino_http`).
  /// - Web: starts the JavaScript SDK's network logger (fetch and
  ///   XMLHttpRequest).
  /// - Android, iOS and Web: requests logged from Dart ([logNetworkRequest],
  ///   used by the Gleap http and dio interceptors, and [attachNetworkLogs])
  ///   are accepted again after [stopNetworkLogging]. Android has no native
  ///   recording.
  ///
  /// Can be called before or after [initialize].
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> startNetworkLogging() async {
    _networkLogStore.setEnabled(true);

    if (kIsWeb || io.Platform.isIOS) {
      await _channel.invokeMethod('startNetworkLogging');
    }
  }

  /// ### stopNetworkLogging
  ///
  /// Stops network logging, also when network logs are turned on in the
  /// Gleap dashboard, until [startNetworkLogging] is called. Requests logged
  /// before stay attached.
  ///
  /// - Android, iOS and Web: [logNetworkRequest] and [attachNetworkLogs]
  ///   ignore new requests.
  /// - iOS: stops the native recording of NSURLSession requests.
  /// - Web: the JavaScript SDK's network logger (fetch and XMLHttpRequest)
  ///   can't be stopped; it keeps logging when the dashboard or
  ///   [startNetworkLogging] started it.
  ///
  /// Can be called before or after [initialize].
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> stopNetworkLogging() async {
    _networkLogStore.setEnabled(false);

    if (kIsWeb || io.Platform.isIOS) {
      await _channel.invokeMethod('stopNetworkLogging');
    }
  }

  /// The logged network requests as they are handed to the native SDK
  /// (redacted, oldest first).
  @visibleForTesting
  static List<Map<String, dynamic>> get debugNetworkLogs =>
      _networkLogStore.entries;

  /// Drops the logged network requests.
  @visibleForTesting
  static void debugClearNetworkLogs() {
    _networkLogStore.clear();
  }

  /// ### trackEvent
  ///
  /// Logs a custom event
  ///
  /// **Params**
  ///
  /// [name] Name of the event
  ///
  /// [data] Data passed with the event.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> trackEvent({
    required String name,
    Map<String, dynamic>? data,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint('trackEvent is not available for current operating system');
      return;
    }

    data ??= <String, dynamic>{};

    await _channel.invokeMethod('trackEvent', {'name': name, 'data': data});
  }

  /// ### trackPage
  ///
  /// Tracks a custom page view
  ///
  /// **Params**
  ///
  /// [pageName] Name of the page
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> trackPage({
    required String pageName,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint('trackPage is not available for current operating system');
      return;
    }

    await _channel.invokeMethod('trackPage', {'pageName': pageName});
  }

  /// ### addAttachment
  ///
  /// Attaches a file to the bug report
  ///
  /// **Params**
  ///
  /// [fileName] The file name
  ///
  /// [base64file] The base64-encoded file to attach to the bug report
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS
  static Future<void> addAttachment({
    required String base64file,
    required String fileName,
  }) async {
    if (kIsWeb || (!io.Platform.isAndroid && !io.Platform.isIOS)) {
      debugPrint('addAttachment is not available for current operating system');
      return;
    }

    await _channel.invokeMethod(
      'addAttachment',
      {
        'base64file': base64file,
        'fileName': fileName,
      },
    );
  }

  /// ### removeAllAttachments
  ///
  /// Removes all attachments
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS
  static Future<void> removeAllAttachments() async {
    if (kIsWeb || (!io.Platform.isAndroid && !io.Platform.isIOS)) {
      debugPrint(
        'removeAllAttachments is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('removeAllAttachments');
  }

  /// ### open
  ///
  /// Opens the feedback widget
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> open() async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openWidget is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('openWidget');
  }

  /// ### close
  ///
  /// Closes the feedback widget
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> close() async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'closeWidget is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('closeWidget');
  }

  /// ### enableDebugConsoleLog
  ///
  /// Enables console logs in debug mode
  ///
  /// **Available Platforms**
  ///
  /// iOS
  static Future<void> enableDebugConsoleLog() async {
    if (kIsWeb || !io.Platform.isIOS) {
      debugPrint(
        'enableDebugConsoleLog is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('enableDebugConsoleLog');
  }

  /// ### setRegion
  ///
  /// Set the data region of your Gleap project ('eu' or 'us'). Defaults to
  /// 'eu'. Must be called before [initialize].
  ///
  /// Sets the api url, the websocket api url and the realtime host for the
  /// region at once. The frame, banner and modal urls are global and stay
  /// unchanged. A manual setter ([setApiUrl], [setWSApiUrl],
  /// [setRealtimeHost]) called after [setRegion] overrides that single host.
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setRegion({required String region}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setRegion is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'setRegion',
      {
        'region': region,
      },
    );
  }

  /// ### setApiUrl
  ///
  /// Set a custom api url
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setApiUrl({required String url}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setApiUrl is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'setApiUrl',
      {
        'url': url,
      },
    );
  }

  /// ### setFrameUrl
  ///
  /// Set a custom widget url
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setFrameUrl({required String url}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setFrameUrl is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'setFrameUrl',
      {
        'url': url,
      },
    );
  }

  /// ### setWSApiUrl
  ///
  /// Set a custom websocket api url
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setWSApiUrl({required String url}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setWSApiUrl is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'setWSApiUrl',
      {
        'url': url,
      },
    );
  }

  /// ### setRealtimeHost
  ///
  /// Set a custom realtime host (hostname only, without protocol or path)
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setRealtimeHost({required String host}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setRealtimeHost is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'setRealtimeHost',
      {
        'host': host,
      },
    );
  }

  /// ### setBannerUrl
  ///
  /// Set a custom banner url
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setBannerUrl({required String url}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setBannerUrl is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'setBannerUrl',
      {
        'url': url,
      },
    );
  }

  /// ### setModalUrl
  ///
  /// Set a custom modal url
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setModalUrl({required String url}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setModalUrl is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'setModalUrl',
      {
        'url': url,
      },
    );
  }

  /// ### isOpened
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<bool> isOpened() async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'isOpened is not available for current operating system',
      );
      return false;
    }

    return await _channel.invokeMethod<bool>('isOpened') ?? false;
  }

  /// ### log
  ///
  /// Custom logs allow you to create logs in the Gleap activity log.
  /// There are three severity types available for logs: ERROR, WARNING and INFO.
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> log({
    required String message,
    LogLevel logLevel = LogLevel.INFO,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'log is not available for current operating system',
      );
      return;
    }

    String preparedSevernity = _getLogSevernityValue(logLevel);

    await _channel.invokeMethod(
      'log',
      {
        'message': message,
        'logLevel': preparedSevernity,
      },
    );
  }

  /// ### disableConsoleLog
  ///
  /// It is possible to disable the default collection of console logs by calling the following method prior to the initialization of Gleap.
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> disableConsoleLog() async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'disableConsoleLog is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('disableConsoleLog');
  }

  /// ### showFeedbackButton
  ///
  /// Hides or shows the feedback button
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> showFeedbackButton(bool visible) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'showFeedbackButton is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('showFeedbackButton', {'visible': visible});
  }

  /// ### openChecklists
  ///
  /// Opens the checklist overview.
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> openChecklists({required bool showBackButton}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openChecklists is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('openChecklists', {
      'showBackButton': showBackButton,
    });
  }

  /// ### openChecklist
  ///
  /// Opens an existing checklist.
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> openChecklist({
    required String checklistId,
    required bool showBackButton,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openChecklist is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('openChecklist', {
      'checklistId': checklistId,
      'showBackButton': showBackButton,
    });
  }

  /// ### startChecklist
  ///
  /// Starts a new checklist for the given outbound.
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> startChecklist({
    required String outboundId,
    required bool showBackButton,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'startChecklist is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('startChecklist', {
      'outboundId': outboundId,
      'showBackButton': showBackButton,
    });
  }

  /// ### openNews
  ///
  /// Opens the news feed in the widget
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> openNews({required bool showBackButton}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openNews is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('openNews', {'showBackButton': showBackButton});
  }

  /// ### openNewsArticle
  ///
  /// Opens a news article in the widget
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> openNewsArticle({
    required String articleId,
    required bool showBackButton,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openNewsArticle is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('openNewsArticle', {
      'articleId': articleId,
      'showBackButton': showBackButton,
    });
  }

  /// ### openFeatureRequests
  ///
  /// Opens the feature request portal within the widget
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> openFeatureRequests({
    required bool showBackButton,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openFeatureRequests is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('openFeatureRequests', {
      'showBackButton': showBackButton,
    });
  }

  /// ### openHelpCenter
  ///
  /// Opens the help center within the widget
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> openHelpCenter({required bool showBackButton}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openHelpCenter is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('openHelpCenter', {
      'showBackButton': showBackButton,
    });
  }

  /// ### openHelpCenterArticle
  ///
  /// Opens the help center article within the widget
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> openHelpCenterArticle({
    required String articleId,
    required bool showBackButton,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openHelpCenterArticle is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('openHelpCenterArticle', {
      'articleId': articleId,
      'showBackButton': showBackButton,
    });
  }

  /// ### askAI
  ///
  /// Asks the AI a question
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> askAI({
    required String question,
    required bool showBackButton,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'askAI is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('askAI', {
      'question': question,
      'showBackButton': showBackButton,
    });
  }

  /// ### openHelpCenterCollection
  ///
  /// Opens the help center collection within the widget
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> openHelpCenterCollection({
    required String collectionId,
    required bool showBackButton,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openHelpCenterCollection is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('openHelpCenterCollection', {
      'collectionId': collectionId,
      'showBackButton': showBackButton,
    });
  }

  /// ### searchHelpCenter
  ///
  /// Searches the help center within the widget
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> searchHelpCenter({
    required String term,
    required bool showBackButton,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'searchHelpCenter is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('searchHelpCenter', {
      'term': term,
      'showBackButton': showBackButton,
    });
  }

  /// ### isUserIdentified
  ///
  /// Returns true if the user is identified
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<bool> isUserIdentified() async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'isUserIdentified is not available for current operating system',
      );
      return false;
    }

    return await _channel.invokeMethod<bool>('isUserIdentified') ?? false;
  }

  /// ### getIdentity
  ///
  /// Returns the current identity, or null when there is none
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<GleapUserProperty?> getIdentity() async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'getIdentity is not available for current operating system',
      );
      return null;
    }

    try {
      dynamic userProperty = await _channel.invokeMethod('getIdentity');
      if (userProperty == null) {
        return null;
      }

      return GleapUserProperty.fromJson(json.decode(json.encode(userProperty)));
    } catch (err) {
      return null;
    }
  }

  /// ### registerPushMessageGroup
  ///
  /// Registers a callback for push messages
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static void registerPushMessageGroup({
    required Function(String topic) callbackHandler,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'registerPushMessageGroup is not available for current operating system',
      );
      return;
    }

    if (_callbackItems
        .where((CallbackItem element) =>
            element.callbackName == 'registerPushMessageGroup')
        .isNotEmpty) {
      debugPrint(
        'registerPushMessageGroup is already registered.',
      );
      return;
    }

    _callbackItems.add(
      CallbackItem(
        callbackName: 'registerPushMessageGroup',
        callbackHandler: callbackHandler,
      ),
    );
  }

  /// ### unregisterPushMessageGroup
  ///
  /// Unregisters a callback for push messages
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static void unregisterPushMessageGroup({
    required Function(String topic) callbackHandler,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'unregisterPushMessageGroup is not available for current operating system',
      );
      return;
    }

    if (_callbackItems
        .where((CallbackItem element) =>
            element.callbackName == 'unregisterPushMessageGroup')
        .isNotEmpty) {
      debugPrint(
        'unregisterPushMessageGroup is already registered.',
      );
      return;
    }

    _callbackItems.add(
      CallbackItem(
        callbackName: 'unregisterPushMessageGroup',
        callbackHandler: callbackHandler,
      ),
    );
  }

  /// ### showSurvey
  ///
  /// Shows a survey
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> showSurvey({
    required String surveyId,
    SurveyFormat format = SurveyFormat.SURVEY,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'showSurvey is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('showSurvey', {
      'surveyId': surveyId,
      'format': _getSurveyFormatValue(format),
    });
  }

  /// ### setTags
  ///
  /// Sets tags which will be passed with the Gleap tickets
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setTags({required List<String> tags}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setTags is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('setTags', {'tags': tags});
  }

  /// ### setDisableInAppNotifications
  ///
  /// Disables the in-app notifications
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setDisableInAppNotifications({
    required bool disable,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setDisableInAppNotifications is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'setDisableInAppNotifications',
      {'disable': disable},
    );
  }

  /// ### setNotificationContainerOffset
  ///
  /// Sets an offset for the in-app notification container.
  ///
  /// **Params**
  ///
  /// [x] Horizontal offset.
  ///
  /// [y] Vertical offset.
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web (no-op on Web)
  static Future<void> setNotificationContainerOffset({
    required double x,
    required double y,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setNotificationContainerOffset is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'setNotificationContainerOffset',
      {
        'x': x,
        'y': y,
      },
    );
  }

  /// ### openConversation
  ///
  /// Opens the conversation with the given share token
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> openConversation({required String shareToken}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openConversation is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'openConversation',
      {'shareToken': shareToken},
    );
  }

  /// ### openConversations
  ///
  /// Opens the conversation overview
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> openConversations() async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openConversations is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('openConversations');
  }

  /// ### openProtectedFileFromUrl
  ///
  /// Opens the conversation of a protected file from an emailed file link.
  /// With "Protect new files" on (Settings → Security → Conversation files),
  /// email replies link attachments to your customer application URL with a
  /// `gleapFile` query parameter.
  /// Pass the link that opened the app (e.g. from app_links or uni_links).
  /// The conversation opens once the user is signed in with an identity
  /// token ([setUserJwt]); the link alone grants nothing.
  ///
  /// Returns true if the url carries a Gleap file reference.
  ///
  /// **Params**
  ///
  /// [url] The link that opened the app.
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS (on web the JavaScript SDK opens `?gleapFile=` links
  /// on page load by itself, so this always returns false there)
  static Future<bool> openProtectedFileFromUrl({required String url}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'openProtectedFileFromUrl is not available for current operating system',
      );
      return false;
    }

    return await _channel.invokeMethod(
          'openProtectedFileFromUrl',
          {'url': url},
        ) ??
        false;
  }

  /// ### handlePushNotification
  ///
  /// Handles a push notification
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS
  static Future<void> handlePushNotification({
    required Map<String, dynamic> data,
  }) async {
    if (kIsWeb || (!io.Platform.isAndroid && !io.Platform.isIOS)) {
      debugPrint(
        'handlePushNotification is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('handlePushNotification', {
      'data': data,
    });
  }

  /// ### startBot
  ///
  /// Starts a bot
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> startBot({
    required String botId,
    bool showBackButton = true,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'startBot is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('startBot', {
      'botId': botId,
      'showBackButton': showBackButton,
    });
  }

  /// ### setNetworkLogsBlacklist
  ///
  /// Set a blacklist for network logs: requests whose url contains one of
  /// the entries are not sent. Urls containing gleap.io / gleap.ai are always
  /// excluded. Each call replaces the previous list.
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setNetworkLogsBlacklist({
    required List<String> blacklist,
  }) async {
    _networkLogStore.setBlacklist(blacklist);

    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setNetworkLogsBlacklist is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('setNetworkLogsBlacklist', {
      'blacklist': blacklist,
    });
  }

  /// ### setNetworkLogPropsToIgnore
  ///
  /// Set a list of properties to remove from network logs: request and
  /// response headers, JSON body keys (at any depth; `user.password` also
  /// works as a path), form fields and url query parameters with one of
  /// these names are removed (case-insensitive). Authorization and cookie
  /// headers are always masked. Each call replaces the previous list.
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setNetworkLogPropsToIgnore({
    required List<String> propsToIgnore,
  }) async {
    _networkLogStore.setPropsToIgnore(propsToIgnore);

    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setNetworkLogPropsToIgnore is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('setNetworkLogPropsToIgnore', {
      'networkLogPropsToIgnore': propsToIgnore,
    });
  }

  /// ### setEnvDataPropsToIgnore
  ///
  /// Set a list of env data properties to ignore. The keys in [propsToIgnore]
  /// (exact and case-sensitive, e.g. 'deviceName', 'batteryLevel' or
  /// 'currentUrl') are removed from the env data before a ticket or
  /// conversation is sent. Each call replaces the previous list; an empty
  /// list resets it. Can be called before or after [initialize] and applies
  /// to the next ticket.
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setEnvDataPropsToIgnore({
    required List<String> propsToIgnore,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setEnvDataPropsToIgnore is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('setEnvDataPropsToIgnore', {
      'envDataPropsToIgnore': propsToIgnore,
    });
  }

  /// ### setDisableEnvData
  ///
  /// Disables the env data. While disabled, no env data is collected at all
  /// and tickets are sent with empty env data. Pass `false` to collect it
  /// again. Can be called before or after [initialize] and applies to the
  /// next ticket.
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setDisableEnvData({
    required bool disable,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setDisableEnvData is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'setDisableEnvData',
      {'disable': disable},
    );
  }

  /// ### setColorScheme
  ///
  /// Sets the color scheme of the Gleap widget and overrides the color scheme
  /// configured in the Gleap dashboard. Only takes effect when "Adapt to dark /
  /// light mode" is enabled in the dashboard; otherwise the widget always keeps
  /// its normal colors. Before the first call the dashboard setting applies.
  ///
  /// - `'auto'` follows the device appearance (dark/light mode) on Android and
  ///   iOS, and the page theme on web.
  /// - `'light'` / `'dark'` force a scheme. Apps with their own in-app theme
  ///   toggle should pass the scheme explicitly, e.g. from
  ///   `Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light'`,
  ///   and call this again whenever the app theme changes.
  ///
  /// In dark mode the widget uses the dark mode colors, logo, header image and
  /// composer glow set in the Gleap dashboard; without dark colors it keeps
  /// its normal colors. [lightBackgroundColor] / [darkBackgroundColor] override
  /// the background in light / dark mode. Colors are hex strings (`#rrggbb`).
  /// Can be called before or after [initialize] and applies live.
  ///
  /// **Params**
  ///
  /// [colorScheme] `'auto'`, `'light'` or `'dark'`
  ///
  /// [lightBackgroundColor] Background used in light mode (optional)
  ///
  /// [darkBackgroundColor] Background used in dark mode (optional)
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setColorScheme({
    required String colorScheme,
    String? lightBackgroundColor,
    String? darkBackgroundColor,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setColorScheme is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('setColorScheme', {
      'colorScheme': colorScheme,
      'lightBackgroundColor': lightBackgroundColor,
      'darkBackgroundColor': darkBackgroundColor,
    });
  }

  /// ### setCaptureEnabled
  ///
  /// Enables or disables screenshots and screen recordings for capture
  /// requests: when a workflow, an AI agent or a teammate asks the user in
  /// the widget to show the issue, the widget steps aside, a small bar lets
  /// the user go to the right screen, and the SDK captures the app once they
  /// tap Capture (or records it between Start and Stop). Nothing is captured
  /// without that tap. While disabled, the widget only offers to upload a
  /// file. Enabled by default; can be called before or after [initialize].
  ///
  /// **Params**
  ///
  /// [enabled] `false` to turn screenshots and recordings off
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> setCaptureEnabled({required bool enabled}) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setCaptureEnabled is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('setCaptureEnabled', {'enabled': enabled});
  }

  /// ### setRemoteLogCollectionEnabled
  ///
  /// Enables or disables sending the app's logs for capture requests: a
  /// workflow or an AI agent can ask for the logs while the app runs (no
  /// user action), and screenshots and recordings can bring the logs around
  /// them. The logs are what a bug report carries (console and network logs,
  /// custom data, env data, custom events; the replay only when it is asked
  /// for and enabled in the dashboard), and the existing settings still apply
  /// (e.g. [disableConsoleLog], [setDisableEnvData]). While disabled, log
  /// requests are answered as not supported and captures are sent without
  /// logs. Enabled by default; can be called before or after [initialize].
  ///
  /// **Params**
  ///
  /// [enabled] `false` to never send logs for capture requests
  ///
  /// **Available Platforms**
  ///
  /// Android, iOS, Web
  static Future<void> setRemoteLogCollectionEnabled({
    required bool enabled,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setRemoteLogCollectionEnabled is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod(
      'setRemoteLogCollectionEnabled',
      {'enabled': enabled},
    );
  }

  /// ### registerAgentTool
  ///
  /// Registers the handler for a Frontend tool defined on your AI agent in
  /// the Gleap dashboard. The agent calls the handler with the configured
  /// parameters and waits for the returned result (String or JSON-encodable
  /// object, which gets stringified).
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> registerAgentTool({
    required String name,
    required GleapAgentToolHandler handler,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'registerAgentTool is not available for current operating system',
      );
      return;
    }

    _registeredAgentTools[name] = handler;

    // registerAgentTool may be called before initialize().
    _initCallbackHandler();

    await _channel.invokeMethod('registerAgentTool', {
      'name': name,
    });
  }

  /// ### setTicketAttribute
  ///
  /// Set a ticket attribute
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> setTicketAttribute({
    required String key,
    required dynamic value,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'setTicketAttribute is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('setTicketAttribute', {
      'key': key,
      'value': value,
    });
  }

  /// ### unsetTicketAttribute
  ///
  /// Unsets a ticket attribute
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> unsetTicketAttribute({
    required String key,
  }) async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'unsetTicketAttribute is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('unsetTicketAttribute', {
      'key': key,
    });
  }

  /// ### clearTicketAttributes
  ///
  /// Clears all ticket attributes
  ///
  /// **Available Platforms**
  ///
  /// Web, Android, iOS
  static Future<void> clearTicketAttributes() async {
    if (!kIsWeb && !io.Platform.isAndroid && !io.Platform.isIOS) {
      debugPrint(
        'clearTicketAttributes is not available for current operating system',
      );
      return;
    }

    await _channel.invokeMethod('clearTicketAttributes');
  }
}
