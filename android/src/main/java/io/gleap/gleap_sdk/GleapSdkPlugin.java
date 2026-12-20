package io.gleap.gleap_sdk;

import android.app.Application;
import android.content.Context;
import android.graphics.Bitmap;
import android.os.Handler;
import android.os.Looper;
import android.util.Base64;

import androidx.annotation.NonNull;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.MethodChannel.MethodCallHandler;
import io.flutter.plugin.common.MethodChannel.Result;

import io.gleap.APPLICATIONTYPE;
import io.gleap.Gleap;
import io.gleap.GleapActivationMethod;
import io.gleap.GleapLogFlushHandler;
import io.gleap.GleapLogLevel;
import io.gleap.GleapSessionProperties;
import io.gleap.GleapUserJwtProvider;
import io.gleap.PrefillHelper;
import io.gleap.SurveyType;
import io.gleap.callbacks.AiToolExecutedCallback;
import io.gleap.callbacks.BannerHeightChangedCallback;
import io.gleap.callbacks.ConfigLoadedCallback;
import io.gleap.callbacks.CustomActionCallback;
import io.gleap.callbacks.FeedbackFlowStartedCallback;
import io.gleap.callbacks.FeedbackSendingFailedCallback;
import io.gleap.callbacks.FeedbackSentCallback;
import io.gleap.callbacks.GetBitmapCallback;
import io.gleap.callbacks.GleapAgentToolHandler;
import io.gleap.callbacks.GleapAgentToolResultCallback;
import io.gleap.callbacks.InitializedCallback;
import io.gleap.callbacks.NotificationUnreadCountUpdatedCallback;
import io.gleap.callbacks.OutboundSentCallback;
import io.gleap.callbacks.RegisterPushMessageGroupCallback;
import io.gleap.callbacks.UnRegisterPushMessageGroupCallback;
import io.gleap.callbacks.WidgetClosedCallback;
import io.gleap.callbacks.WidgetOpenedCallback;

public class GleapSdkPlugin implements FlutterPlugin, MethodCallHandler {
    private volatile MethodChannel channel;
    private static Application application;
    private volatile FlutterPluginBinding flutterPluginBinding;
    private final Handler uiThreadHandler = new Handler(Looper.getMainLooper());
    // False once the engine is gone: callbacks and log flushes guard against a detached channel.
    private volatile boolean attachedToEngine = false;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding flutterPluginBinding) {
        MethodChannel methodChannel = new MethodChannel(flutterPluginBinding.getBinaryMessenger(), "gleap_sdk");
        methodChannel.setMethodCallHandler(this);
        this.channel = methodChannel;
        this.flutterPluginBinding = flutterPluginBinding;
        this.attachedToEngine = true;

        Context appContext = flutterPluginBinding.getApplicationContext();
        if (appContext instanceof Application) {
            application = (Application) appContext;
        }
    }

    private void initCustomAction() {
        Gleap.getInstance().setFeedbackFlowStartedCallback(new FeedbackFlowStartedCallback() {
            @Override
            public void invoke(final String message) {
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("feedbackFlowStarted", message);
                    }
                });
            }
        });

        Gleap.getInstance().setWidgetOpenedCallback(new WidgetOpenedCallback() {
            @Override
            public void invoke() {
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("widgetOpened", null);
                    }
                });
            }
        });

        Gleap.getInstance().setWidgetClosedCallback(new WidgetClosedCallback() {
            @Override
            public void invoke() {
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("widgetClosed", null);
                    }
                });
            }
        });

        Gleap.getInstance().setFeedbackSentCallback(new FeedbackSentCallback() {
            @Override
            public void invoke(final JSONObject jsonObject) {
                final String jsonString = jsonObject != null ? jsonObject.toString() : "{}";
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("feedbackSent", jsonString);
                    }
                });
            }
        });

        Gleap.getInstance().setOutboundSentCallback(new OutboundSentCallback() {
            @Override
            public void invoke(final JSONObject jsonObject) {
                final String jsonString = jsonObject != null ? jsonObject.toString() : "{}";
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("outboundSent", jsonString);
                    }
                });
            }
        });

        Gleap.getInstance().setFeedbackSendingFailedCallback(new FeedbackSendingFailedCallback() {
            @Override
            public void invoke(final String message) {
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("feedbackSendingFailed", null);
                    }
                });
            }
        });

        Gleap.getInstance().setAiToolExecutedCallback(new AiToolExecutedCallback() {
            @Override
            public void aiToolExecuted(final JSONObject jsonObject) {
                final String jsonString = jsonObject != null ? jsonObject.toString() : "{}";
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("toolExecution", jsonString);
                    }
                });
            }
        });

        Gleap.getInstance().setRegisterPushMessageGroupCallback(new RegisterPushMessageGroupCallback() {
            @Override
            public void invoke(final String pushMessageGroup) {
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("registerPushMessageGroup", pushMessageGroup);
                    }
                });
            }
        });

        Gleap.getInstance().setUnRegisterPushMessageGroupCallback(new UnRegisterPushMessageGroupCallback() {
            @Override
            public void invoke(final String pushMessageGroup) {
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("unregisterPushMessageGroup", pushMessageGroup);
                    }
                });
            }
        });

        Gleap.getInstance().setInitializedCallback(new InitializedCallback() {
            @Override
            public void initialized() {
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("initialized", null);
                    }
                });
            }
        });

        Gleap.getInstance().setConfigLoadedCallback(new ConfigLoadedCallback() {
            @Override
            public void configLoaded(final JSONObject flowConfig) {
                if (flowConfig == null) {
                    return;
                }
                final ArrayList<String> propsToIgnore =
                        jsonArrayToStringList(flowConfig.optJSONArray("networkLogPropsToIgnore"));
                final ArrayList<String> blacklist =
                        jsonArrayToStringList(flowConfig.optJSONArray("networkLogBlacklist"));
                final Map<String, Object> payload = new HashMap<>();
                payload.put("networkLogPropsToIgnore", propsToIgnore);
                payload.put("networkLogBlacklist", blacklist);
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("networkLogConfigUpdated", payload);
                    }
                });
            }
        });

        Gleap.getInstance().registerCustomAction(new CustomActionCallback() {
            @Override
            public void invoke(final String message, final String shareToken) {
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        Map<String, String> map = new HashMap<>();
                        map.put("name", message);
                        activeChannel.invokeMethod("customActionTriggered", map);
                    }
                });
            }
        });

        Gleap.getInstance().setNotificationUnreadCountUpdatedCallback(new NotificationUnreadCountUpdatedCallback() {
            @Override
            public void invoke(final int count) {
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("notificationCountUpdated", count);
                    }
                });
            }
        });

        Gleap.getInstance().setBannerHeightChangedCallback(new BannerHeightChangedCallback() {
            @Override
            public void invoke(final int height) {
                uiThreadHandler.post(() -> {
                    final MethodChannel activeChannel = channel;
                    if (attachedToEngine && activeChannel != null) {
                        activeChannel.invokeMethod("bannerHeightChanged", height);
                    }
                });
            }
        });
    }

    private void initialize() {
        Gleap.getInstance().setBitmapCallback(new GetBitmapCallback() {
            @Override
            public Bitmap getBitmap() {
                final FlutterPluginBinding binding = flutterPluginBinding;
                if (!attachedToEngine || binding == null
                        || binding.getFlutterEngine() == null
                        || binding.getFlutterEngine().getRenderer() == null) {
                    return null;
                }
                return binding.getFlutterEngine().getRenderer().getBitmap();
            }
        });
    }

    /**
     * Capture requests: before the native SDK collects the logs for a request, Dart hands over the
     * network logs it still buffers (pushed at most every 500 ms otherwise). The SDK calls this on
     * the main thread and waits at most 500 ms for done.
     */
    private void registerLogFlushHandler() {
        try {
            Gleap.getInstance().setLogFlushHandler(new GleapLogFlushHandler() {
                @Override
                public void onFlushRequested(final Runnable done) {
                    requestLogFlush(done);
                }
            });
        } catch (Throwable ex) {
            System.out.println(ex);
        }
    }

    private void requestLogFlush(final Runnable done) {
        if (done == null) {
            return;
        }
        if (Looper.myLooper() != Looper.getMainLooper()) {
            uiThreadHandler.post(() -> requestLogFlush(done));
            return;
        }
        final MethodChannel flushChannel = channel;
        if (!attachedToEngine || flushChannel == null) {
            done.run();
            return;
        }
        try {
            flushChannel.invokeMethod("flushLogs", null, new MethodChannel.Result() {
                @Override
                public void success(Object flushResult) {
                    done.run();
                }

                @Override
                public void error(String errorCode, String errorMessage, Object errorDetails) {
                    done.run();
                }

                @Override
                public void notImplemented() {
                    done.run();
                }
            });
        } catch (Throwable ex) {
            done.run();
        }
    }

    private boolean getBooleanArg(@NonNull MethodCall call, String key, boolean defaultValue) {
        Object value = call.argument(key);
        return value instanceof Boolean ? (Boolean) value : defaultValue;
    }

    private String getStringArg(@NonNull MethodCall call, String key) {
        Object value = call.argument(key);
        return value instanceof String ? (String) value : null;
    }

    private Map<?, ?> getMapArg(@NonNull MethodCall call, String key) {
        Object value = call.argument(key);
        return value instanceof Map ? (Map<?, ?>) value : null;
    }

    private String[] getStringArrayArg(@NonNull MethodCall call, String key) {
        Object value = call.argument(key);
        if (!(value instanceof List)) {
            return new String[0];
        }
        List<?> rawList = (List<?>) value;
        ArrayList<String> items = new ArrayList<>();
        for (Object item : rawList) {
            if (item instanceof String) {
                items.add((String) item);
            }
        }
        return items.toArray(new String[0]);
    }

    private ArrayList<String> jsonArrayToStringList(JSONArray array) {
        ArrayList<String> list = new ArrayList<>();
        if (array == null) {
            return list;
        }
        for (int i = 0; i < array.length(); i++) {
            if (!array.isNull(i)) {
                String value = array.optString(i, null);
                if (value != null && !value.isEmpty()) {
                    list.add(value);
                }
            }
        }
        return list;
    }

    private GleapSessionProperties buildSessionProperties(Map<?, ?> userPropsMap) throws JSONException {
        JSONObject gleapUserProperty = new JSONObject(userPropsMap);
        GleapSessionProperties gleapUserProperties = new GleapSessionProperties();

        if (gleapUserProperty.has("email") && !gleapUserProperty.isNull("email")) {
            gleapUserProperties.setEmail(gleapUserProperty.getString("email"));
        }
        if (gleapUserProperty.has("name") && !gleapUserProperty.isNull("name")) {
            gleapUserProperties.setName(gleapUserProperty.getString("name"));
        }
        if (gleapUserProperty.has("phone") && !gleapUserProperty.isNull("phone")) {
            gleapUserProperties.setPhone(gleapUserProperty.getString("phone"));
        }
        if (gleapUserProperty.has("value") && !gleapUserProperty.isNull("value")) {
            gleapUserProperties.setValue(gleapUserProperty.getDouble("value"));
        }
        if (gleapUserProperty.has("sla") && !gleapUserProperty.isNull("sla")) {
            gleapUserProperties.setSla(gleapUserProperty.getDouble("sla"));
        }
        if (gleapUserProperty.has("plan") && !gleapUserProperty.isNull("plan")) {
            gleapUserProperties.setPlan(gleapUserProperty.getString("plan"));
        }
        if (gleapUserProperty.has("companyId") && !gleapUserProperty.isNull("companyId")) {
            gleapUserProperties.setCompanyId(gleapUserProperty.getString("companyId"));
        }
        if (gleapUserProperty.has("companyName") && !gleapUserProperty.isNull("companyName")) {
            gleapUserProperties.setCompanyName(gleapUserProperty.getString("companyName"));
        }
        if (gleapUserProperty.has("avatar") && !gleapUserProperty.isNull("avatar")) {
            gleapUserProperties.setAvatar(gleapUserProperty.getString("avatar"));
        }
        if (gleapUserProperty.has("customData") && !gleapUserProperty.isNull("customData")) {
            JSONObject customData = gleapUserProperty.optJSONObject("customData");
            if (customData != null) {
                gleapUserProperties.setCustomData(customData);
            }
        }
        if (gleapUserProperty.has("lang") && !gleapUserProperty.isNull("lang")) {
            String lang = gleapUserProperty.optString("lang", "");
            if (!lang.isEmpty()) {
                Gleap.getInstance().setLanguage(lang);
            }
        }

        return gleapUserProperties;
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull Result result) {
        switch (call.method) {
            case "initialize":
                Gleap.getInstance().setApplicationType(APPLICATIONTYPE.FLUTTER);

                // The Project ID (formerly the SDK key): projectId, or the former token argument.
                String projectId = getStringArg(call, "projectId");
                if (projectId == null || projectId.isEmpty()) {
                    projectId = getStringArg(call, "token");
                }
                if (application != null && projectId != null && !projectId.isEmpty()) {
                    Gleap.initialize(projectId, application);
                }

                try {
                    JSONObject body = new JSONObject();
                    body.put("page", "MainPage");
                    Gleap.getInstance().trackEvent("pageView", body);
                } catch (Exception ignore) {
                }

                initialize();
                initCustomAction();
                registerLogFlushHandler();

                result.success(null);
                break;

            case "startFeedbackFlow":
                Gleap.getInstance().startFeedbackFlow(
                        getStringArg(call, "action"),
                        getBooleanArg(call, "showBackButton", true));
                result.success(null);
                break;

            case "sendSilentCrashReport": {
                Gleap.SEVERITY severity = Gleap.SEVERITY.MEDIUM;
                String severityArg = getStringArg(call, "severity");
                if ("LOW".equals(severityArg)) {
                    severity = Gleap.SEVERITY.LOW;
                } else if ("MEDIUM".equals(severityArg)) {
                    severity = Gleap.SEVERITY.MEDIUM;
                } else if ("HIGH".equals(severityArg)) {
                    severity = Gleap.SEVERITY.HIGH;
                }

                try {
                    Map<?, ?> excludeMap = getMapArg(call, "excludeData");
                    String description = getStringArg(call, "description");
                    if (excludeMap != null) {
                        JSONObject excludeData = new JSONObject(excludeMap);
                        Gleap.getInstance().sendSilentCrashReport(description, severity, excludeData);
                    } else {
                        Gleap.getInstance().sendSilentCrashReport(description, severity);
                    }
                } catch (Exception ex) {
                }

                result.success(null);
                break;
            }

            case "identify":
            case "identifyContact": {
                String userId = getStringArg(call, "userId");
                String userHash = getStringArg(call, "userHash");
                Map<?, ?> userPropsMap = getMapArg(call, "userProperties");
                if (userPropsMap != null) {
                    try {
                        GleapSessionProperties gleapUserProperties = buildSessionProperties(userPropsMap);
                        if (userHash != null) {
                            gleapUserProperties.setHash(userHash);
                        }
                        Gleap.getInstance().identifyContact(userId, gleapUserProperties);
                    } catch (JSONException e) {
                        e.printStackTrace();
                    }
                } else if (userHash != null) {
                    // The user hash (or identity token) also goes along without user properties.
                    GleapSessionProperties gleapUserProperties = new GleapSessionProperties();
                    gleapUserProperties.setHash(userHash);
                    Gleap.getInstance().identifyContact(userId, gleapUserProperties);
                } else {
                    Gleap.getInstance().identifyContact(userId);
                }

                result.success(null);
                break;
            }

            case "updateContact": {
                Map<?, ?> userPropsMap = getMapArg(call, "userProperties");
                if (userPropsMap != null) {
                    try {
                        GleapSessionProperties gleapUserProperties = buildSessionProperties(userPropsMap);
                        Gleap.getInstance().updateContact(gleapUserProperties);
                    } catch (JSONException e) {
                        e.printStackTrace();
                    }
                }

                result.success(null);
                break;
            }

            case "clearIdentity":
                Gleap.getInstance().clearIdentity();
                result.success(null);
                break;

            case "setUserJwt":
                Gleap.getInstance().setUserJwt(getStringArg(call, "token"));
                result.success(null);
                break;

            case "setSessionDuration": {
                Object rawMilliseconds = call.argument("milliseconds");
                long ms = rawMilliseconds instanceof Number ? ((Number) rawMilliseconds).longValue() : 0L;
                Gleap.getInstance().setSessionDuration(ms);
                result.success(null);
                break;
            }

            case "setAuthTokens": {
                // A null value removes the token.
                Map<String, String> tokens = new HashMap<>();
                Map<?, ?> rawTokens = getMapArg(call, "tokens");
                if (rawTokens != null) {
                    for (Map.Entry<?, ?> entry : rawTokens.entrySet()) {
                        Object value = entry.getValue();
                        if (entry.getKey() instanceof String && (value == null || value instanceof String)) {
                            tokens.put((String) entry.getKey(), (String) value);
                        }
                    }
                }
                Gleap.getInstance().setAuthTokens(tokens);
                result.success(null);
                break;
            }

            case "setUserJwtProviderEnabled":
                if (!Boolean.TRUE.equals(call.argument("enabled"))) {
                    Gleap.getInstance().setUserJwtProvider(null);
                } else {
                    // The provider runs in Dart (requestUserJwt); the native SDK keeps the
                    // rules (one call at a time, 10 s timeout, 30 s pause after a failure).
                    Gleap.getInstance().setUserJwtProvider(new GleapUserJwtProvider() {
                        @Override
                        public void fetchToken(final Callback callback) {
                            uiThreadHandler.post(new Runnable() {
                                @Override
                                public void run() {
                                    final MethodChannel activeChannel = channel;
                                    if (!attachedToEngine || activeChannel == null) {
                                        callback.onToken(null);
                                        return;
                                    }
                                    try {
                                        activeChannel.invokeMethod("requestUserJwt", null, new MethodChannel.Result() {
                                            @Override
                                            public void success(Object token) {
                                                callback.onToken(token instanceof String && !((String) token).isEmpty() ? (String) token : null);
                                            }

                                            @Override
                                            public void error(String errorCode, String errorMessage, Object errorDetails) {
                                                callback.onToken(null);
                                            }

                                            @Override
                                            public void notImplemented() {
                                                callback.onToken(null);
                                            }
                                        });
                                    } catch (Throwable ex) {
                                        callback.onToken(null);
                                    }
                                }
                            });
                        }
                    });
                }
                result.success(null);
                break;

            case "setLanguage":
                Gleap.getInstance().setLanguage(getStringArg(call, "language"));
                result.success(null);
                break;

            case "attachCustomData": {
                Map<?, ?> customDataMap = getMapArg(call, "customData");
                if (customDataMap != null) {
                    JSONObject json = new JSONObject(customDataMap);
                    Gleap.getInstance().attachCustomData(json);
                }
                result.success(null);
                break;
            }

            case "setCustomData":
                Gleap.getInstance().setCustomData(getStringArg(call, "key"), getStringArg(call, "value"));
                result.success(null);
                break;

            case "removeCustomDataForKey":
                Gleap.getInstance().removeCustomDataForKey(getStringArg(call, "key"));
                result.success(null);
                break;

            case "clearCustomData":
                Gleap.getInstance().clearCustomData();
                result.success(null);
                break;

            case "setActivationMethods":
                try {
                    String[] activationMethods = getStringArrayArg(call, "activationMethods");
                    ArrayList<GleapActivationMethod> internalActivationMethods = new ArrayList<>();
                    for (String method : activationMethods) {
                        if ("SHAKE".equalsIgnoreCase(method)) {
                            internalActivationMethods.add(GleapActivationMethod.SHAKE);
                        }
                        if ("SCREENSHOT".equalsIgnoreCase(method)) {
                            internalActivationMethods.add(GleapActivationMethod.SCREENSHOT);
                        }
                    }
                    Gleap.getInstance().setActivationMethods(
                            internalActivationMethods.toArray(new GleapActivationMethod[0]));
                } catch (Exception ex) {
                    System.out.println(ex);
                }

                result.success(null);
                break;

            case "attachNetworkLogs":
                // Replaces the network logs attached from Dart (the full list is sent every
                // time). Entries are handed over as they are (date, method and missing
                // fields included); the Android SDK redacts them when a report is built.
                try {
                    Object networkLogs = call.argument("networkLogs");
                    JSONArray networkLogsArray = networkLogs instanceof Collection
                            ? new JSONArray((Collection<?>) networkLogs)
                            : new JSONArray();
                    Gleap.getInstance().attachNetworkLogs(networkLogsArray);
                } catch (Throwable ex) {
                    System.out.println(ex);
                }

                result.success(null);
                break;

            case "trackEvent": {
                Map<?, ?> dataMap = getMapArg(call, "data");
                JSONObject data = dataMap != null ? new JSONObject(dataMap) : new JSONObject();
                Gleap.getInstance().trackEvent(getStringArg(call, "name"), data);
                result.success(null);
                break;
            }

            case "trackPage":
                try {
                    String pageName = getStringArg(call, "pageName");
                    if (pageName != null) {
                        JSONObject body = new JSONObject();
                        body.put("page", pageName);
                        Gleap.getInstance().trackEvent("pageView", body);
                    }
                } catch (Exception ignore) {
                }
                result.success(null);
                break;

            case "addAttachment":
                try {
                    String rawFileName = getStringArg(call, "fileName");
                    String base64file = getStringArg(call, "base64file");
                    if (rawFileName == null || base64file == null || application == null) {
                        result.success(null);
                        break;
                    }

                    String sanitizedName = sanitizeFileName(rawFileName);
                    if (sanitizedName == null) {
                        throw new NotSupportedFileTypeException();
                    }

                    String mimetype = extractMimeType(base64file);
                    String[] splitted = mimetype.split("/");
                    String fileNameConcated = sanitizedName;
                    if (splitted.length == 2 && !sanitizedName.contains(".")) {
                        fileNameConcated += "." + splitted[1];
                    }

                    if (!checkAllowedEndings(fileNameConcated)) {
                        throw new NotSupportedFileTypeException();
                    }

                    String payload = base64file;
                    if (base64file.startsWith("data:")) {
                        int commaIndex = base64file.indexOf(',');
                        if (commaIndex >= 0) {
                            payload = base64file.substring(commaIndex + 1);
                        }
                    }

                    byte[] fileData = Base64.decode(payload, Base64.DEFAULT);
                    if (fileData == null) {
                        result.success(null);
                        break;
                    }

                    File cacheDir = application.getCacheDir();
                    if (cacheDir == null) {
                        result.success(null);
                        break;
                    }

                    File file = new File(cacheDir, fileNameConcated);
                    String canonicalCachePath = cacheDir.getCanonicalPath();
                    String canonicalFilePath = file.getCanonicalPath();
                    String cachePrefix = canonicalCachePath.endsWith(File.separator)
                            ? canonicalCachePath
                            : canonicalCachePath + File.separator;
                    if (!canonicalFilePath.startsWith(cachePrefix)) {
                        result.success(null);
                        break;
                    }

                    if (!file.exists()) {
                        file.createNewFile();
                    }
                    try (OutputStream stream = new FileOutputStream(file)) {
                        stream.write(fileData);
                    } catch (Exception e) {
                        e.printStackTrace();
                    }

                    if (file.exists()) {
                        Gleap.getInstance().addAttachment(file);
                    } else {
                        System.err.println("Gleap: The file is not existing.");
                    }
                } catch (Exception e) {
                    e.printStackTrace();
                }

                result.success(null);
                break;

            case "removeAllAttachments":
                Gleap.getInstance().removeAllAttachments();
                result.success(null);
                break;
            case "openWidget":
                Gleap.getInstance().open();
                result.success(null);
                break;
            case "closeWidget":
                Gleap.getInstance().close();
                result.success(null);
                break;
            case "setApiUrl":
                Gleap.getInstance().setApiUrl(getStringArg(call, "url"));
                result.success(null);
                break;
            case "setFrameUrl":
                Gleap.getInstance().setFrameUrl(getStringArg(call, "url"));
                result.success(null);
                break;
            case "setRegion":
                Gleap.getInstance().setRegion(getStringArg(call, "region"));
                result.success(null);
                break;
            case "setWSApiUrl":
                Gleap.getInstance().setWSApiUrl(getStringArg(call, "url"));
                result.success(null);
                break;
            case "setRealtimeHost":
                Gleap.getInstance().setRealtimeHost(getStringArg(call, "host"));
                result.success(null);
                break;
            case "setBannerUrl":
                Gleap.getInstance().setBannerUrl(getStringArg(call, "url"));
                result.success(null);
                break;
            case "setModalUrl":
                Gleap.getInstance().setModalUrl(getStringArg(call, "url"));
                result.success(null);
                break;
            case "preFillForm":
                try {
                    Map<?, ?> formDataMap = getMapArg(call, "formData");
                    if (formDataMap != null) {
                        JSONObject prefill = new JSONObject(formDataMap);
                        PrefillHelper.getInstancen().setPrefillData(prefill);
                    }
                } catch (Exception ex) {
                }
                result.success(null);
                break;

            case "isOpened":
                result.success(Gleap.getInstance().isOpened());
                break;
            case "getBannerHeight":
                result.success(Gleap.getInstance().getBannerHeight());
                break;
            case "log": {
                String logLevelArg = getStringArg(call, "logLevel");
                String message = getStringArg(call, "message");
                if (logLevelArg != null) {
                    GleapLogLevel logLevel = GleapLogLevel.INFO;
                    if ("INFO".equals(logLevelArg)) {
                        logLevel = GleapLogLevel.INFO;
                    } else if ("WARNING".equals(logLevelArg)) {
                        logLevel = GleapLogLevel.WARNING;
                    } else if ("ERROR".equals(logLevelArg)) {
                        logLevel = GleapLogLevel.ERROR;
                    }

                    Gleap.getInstance().log(message, logLevel);
                } else {
                    Gleap.getInstance().log(message);
                }

                result.success(true);
                break;
            }
            case "disableConsoleLog":
                Gleap.getInstance().disableConsoleLog();

                result.success(true);
                break;

            case "showFeedbackButton":
                Gleap.getInstance().showFeedbackButton(getBooleanArg(call, "visible", true));

                result.success(true);
                break;

            case "openChecklists":
                Gleap.getInstance().openChecklists(getBooleanArg(call, "showBackButton", true));

                result.success(true);
                break;

            case "startChecklist":
                Gleap.getInstance().startChecklist(
                        getStringArg(call, "outboundId"),
                        getBooleanArg(call, "showBackButton", true));

                result.success(true);
                break;

            case "openChecklist":
                Gleap.getInstance().openChecklist(
                        getStringArg(call, "checklistId"),
                        getBooleanArg(call, "showBackButton", true));

                result.success(true);
                break;

            case "openNews":
                Gleap.getInstance().openNews(getBooleanArg(call, "showBackButton", true));

                result.success(true);
                break;

            case "openNewsArticle":
                Gleap.getInstance().openNewsArticle(
                        getStringArg(call, "articleId"),
                        getBooleanArg(call, "showBackButton", true));

                result.success(true);
                break;

            case "openFeatureRequests":
                Gleap.getInstance().openFeatureRequests(getBooleanArg(call, "showBackButton", true));

                result.success(true);
                break;

            case "openHelpCenter":
                Gleap.getInstance().openHelpCenter(getBooleanArg(call, "showBackButton", true));

                result.success(true);
                break;

            case "openHelpCenterArticle":
                Gleap.getInstance().openHelpCenterArticle(
                        getStringArg(call, "articleId"),
                        getBooleanArg(call, "showBackButton", true));

                result.success(true);
                break;

            case "openHelpCenterCollection":
                Gleap.getInstance().openHelpCenterCollection(
                        getStringArg(call, "collectionId"),
                        getBooleanArg(call, "showBackButton", true));

                result.success(true);
                break;

            case "askAI":
                Gleap.getInstance().askAI(
                        getStringArg(call, "question"),
                        getBooleanArg(call, "showBackButton", true));

                result.success(true);
                break;

            case "searchHelpCenter":
                Gleap.getInstance().searchHelpCenter(
                        getStringArg(call, "term"),
                        getBooleanArg(call, "showBackButton", true));

                result.success(true);
                break;

            case "isUserIdentified":
                boolean isUserIdentified = Gleap.getInstance().isUserIdentified();
                result.success(isUserIdentified);
                break;

            case "getIdentity":
                try {
                    GleapSessionProperties gleapUser = Gleap.getInstance().getIdentity();
                    // No identity: null like on iOS and web (not an empty map).
                    if (gleapUser == null) {
                        result.success(null);
                        break;
                    }

                    Map<String, Object> map = new HashMap<>();
                    map.put("userId", gleapUser.getUserId());
                    map.put("phone", gleapUser.getPhone());
                    map.put("email", gleapUser.getEmail());
                    map.put("name", gleapUser.getName());
                    map.put("plan", gleapUser.getPlan());
                    map.put("companyName", gleapUser.getCompanyName());
                    map.put("companyId", gleapUser.getCompanyId());
                    map.put("avatar", gleapUser.getAvatar());
                    map.put("value", gleapUser.getValue());
                    map.put("sla", gleapUser.getSla());

                    result.success(map);
                } catch (Exception ex) {
                    result.success(null);
                }
                break;

            case "showSurvey": {
                String format = getStringArg(call, "format");
                SurveyType surveyFormat = "survey_full".equals(format)
                        ? SurveyType.SURVEY_FULL
                        : SurveyType.SURVEY;
                Gleap.getInstance().showSurvey(getStringArg(call, "surveyId"), surveyFormat);
                result.success(true);
                break;
            }

            case "setTags":
                Gleap.getInstance().setTags(getStringArrayArg(call, "tags"));
                result.success(true);
                break;

            case "setDisableInAppNotifications":
                Gleap.getInstance().setDisableInAppNotifications(getBooleanArg(call, "disable", false));
                result.success(true);
                break;

            case "setNotificationContainerOffset":
                try {
                    Object rawX = call.argument("x");
                    Object rawY = call.argument("y");
                    Number x = rawX instanceof Number ? (Number) rawX : null;
                    Number y = rawY instanceof Number ? (Number) rawY : null;

                    if (x != null && y != null) {
                        Gleap.getInstance().setNotificationContainerOffset(x.intValue(), y.intValue());
                    }
                } catch (Exception ignore) {
                }

                result.success(null);
                break;

            case "openConversation":
                Gleap.getInstance().openConversation(getStringArg(call, "shareToken"));
                result.success(true);
                break;

            case "openConversations":
                Gleap.getInstance().openConversations();
                result.success(true);
                break;

            case "openProtectedFileFromUrl": {
                String url = getStringArg(call, "url");
                boolean willOpen = url != null && Gleap.getInstance().openProtectedFileFromUrl(url);
                result.success(willOpen);
                break;
            }

            case "handlePushNotification":
                try {
                    Map<?, ?> pushData = getMapArg(call, "data");
                    if (pushData != null) {
                        JSONObject fcmData = new JSONObject(pushData);
                        Gleap.getInstance().handlePushNotification(fcmData);
                    }
                } catch (Exception ignore) {
                }

                result.success(true);
                break;

            case "startBot":
                Gleap.getInstance().startBot(
                        getStringArg(call, "botId"),
                        getBooleanArg(call, "showBackButton", true));
                result.success(null);
                break;

            case "startClassicForm":
                Gleap.getInstance().startClassicForm(
                        getStringArg(call, "formId"),
                        getBooleanArg(call, "showBackButton", true));
                result.success(null);
                break;

            case "startConversation":
                Gleap.getInstance().startConversation(getBooleanArg(call, "showBackButton", true));
                result.success(null);
                break;

            case "setNetworkLogsBlacklist":
                try {
                    Gleap.getInstance().setNetworkLogsBlacklist(getStringArrayArg(call, "blacklist"));
                } catch (Exception ex) {
                    System.out.println(ex);
                }
                result.success(null);
                break;

            case "setNetworkLogPropsToIgnore":
                try {
                    Gleap.getInstance().setNetworkLogPropsToIgnore(
                            getStringArrayArg(call, "networkLogPropsToIgnore"));
                } catch (Exception ex) {
                    System.out.println(ex);
                }
                result.success(null);
                break;

            case "setEnvDataPropsToIgnore":
                Gleap.getInstance().setEnvDataPropsToIgnore(
                        getStringArrayArg(call, "envDataPropsToIgnore"));
                result.success(true);
                break;

            case "setDisableEnvData":
                Gleap.getInstance().setDisableEnvData(getBooleanArg(call, "disable", false));
                result.success(true);
                break;

            case "setColorScheme":
                Gleap.getInstance().setColorScheme(
                        getStringArg(call, "colorScheme"),
                        getStringArg(call, "lightBackgroundColor"),
                        getStringArg(call, "darkBackgroundColor"));
                result.success(true);
                break;

            case "setCaptureEnabled":
                try {
                    Gleap.getInstance().setCaptureEnabled(Boolean.TRUE.equals(call.argument("enabled")));
                } catch (Throwable ex) {
                    System.out.println(ex);
                }
                result.success(null);
                break;

            case "setRemoteLogCollectionEnabled":
                try {
                    Gleap.getInstance().setRemoteLogCollectionEnabled(Boolean.TRUE.equals(call.argument("enabled")));
                } catch (Throwable ex) {
                    System.out.println(ex);
                }
                result.success(null);
                break;

            case "registerAgentTool":
                try {
                    final String toolName = getStringArg(call, "name");
                    if (toolName == null || toolName.isEmpty()) {
                        result.success(null);
                        break;
                    }
                    Gleap.getInstance().registerAgentTool(toolName, new GleapAgentToolHandler() {
                        @Override
                        public void execute(final JSONObject params, final GleapAgentToolResultCallback callback) {
                            uiThreadHandler.post(new Runnable() {
                                @Override
                                public void run() {
                                    final MethodChannel activeChannel = channel;
                                    if (!attachedToEngine || activeChannel == null) {
                                        callback.onResult("Tool execution failed: bridge error.");
                                        return;
                                    }

                                    Map<String, Object> args = new HashMap<>();
                                    args.put("name", toolName);
                                    args.put("params", params != null ? params.toString() : "{}");

                                    try {
                                        activeChannel.invokeMethod("agentToolExecution", args, new MethodChannel.Result() {
                                            @Override
                                            public void success(Object channelResult) {
                                                callback.onResult(channelResult);
                                            }

                                            @Override
                                            public void error(String errorCode, String errorMessage, Object errorDetails) {
                                                callback.onResult("Tool execution failed: " + errorMessage);
                                            }

                                            @Override
                                            public void notImplemented() {
                                                callback.onResult("Tool execution failed: bridge error.");
                                            }
                                        });
                                    } catch (Throwable ex) {
                                        callback.onResult("Tool execution failed: bridge error.");
                                    }
                                }
                            });
                        }
                    });

                    result.success(null);
                } catch (Exception e) {
                    result.success(null);
                }
                break;

            case "setTicketAttribute":
                Gleap.getInstance().setTicketAttribute(getStringArg(call, "key"), call.argument("value"));
                result.success(null);
                break;

            case "unsetTicketAttribute":
                Gleap.getInstance().unsetTicketAttribute(getStringArg(call, "key"));
                result.success(null);
                break;

            case "clearTicketAttributes":
                Gleap.getInstance().clearTicketAttributes();
                result.success(null);
                break;

            default:
                result.notImplemented();
        }
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        attachedToEngine = false;
        final MethodChannel oldChannel = channel;
        channel = null;
        flutterPluginBinding = null;
        if (oldChannel != null) {
            oldChannel.setMethodCallHandler(null);
        }
        try {
            Gleap gleap = Gleap.getInstance();
            gleap.setFeedbackFlowStartedCallback(null);
            gleap.setWidgetOpenedCallback(null);
            gleap.setWidgetClosedCallback(null);
            gleap.setFeedbackSentCallback(null);
            gleap.setOutboundSentCallback(null);
            gleap.setFeedbackSendingFailedCallback(null);
            gleap.setAiToolExecutedCallback(null);
            gleap.setRegisterPushMessageGroupCallback(null);
            gleap.setUnRegisterPushMessageGroupCallback(null);
            gleap.setInitializedCallback(null);
            gleap.setConfigLoadedCallback(null);
            gleap.registerCustomAction(null);
            gleap.setNotificationUnreadCountUpdatedCallback(null);
            gleap.setBannerHeightChangedCallback(null);
            gleap.setBitmapCallback(null);
            gleap.setLogFlushHandler(null);
            gleap.setUserJwtProvider(null);
        } catch (Throwable ignore) {
        }
    }

    /**
     * Extract the MIME type from a base64 string
     *
     * @param encoded Base64 string
     * @return MIME type string
     */
    private String extractMimeType(final String encoded) {
        final Pattern mime = Pattern.compile("^data:([a-zA-Z0-9]+/[a-zA-Z0-9]+).*,.*");
        final Matcher matcher = mime.matcher(encoded);
        if (!matcher.find()) {
            return "";
        }
        return matcher.group(1).toLowerCase(Locale.ROOT);
    }

    /**
     * Strips path separators and rejects empty or traversal-only filenames.
     */
    private String sanitizeFileName(String fileName) {
        if (fileName == null) {
            return null;
        }
        String normalized = fileName.replace('\\', '/');
        int lastSlash = normalized.lastIndexOf('/');
        String baseName = lastSlash >= 0 ? normalized.substring(lastSlash + 1) : normalized;
        baseName = baseName.trim();
        if (baseName.isEmpty() || ".".equals(baseName) || "..".equals(baseName)) {
            return null;
        }
        return baseName;
    }

    private boolean checkAllowedEndings(String fileName) {
        if (fileName == null || fileName.isEmpty()) {
            return false;
        }
        int lastDot = fileName.lastIndexOf('.');
        if (lastDot < 0 || lastDot == fileName.length() - 1) {
            return false;
        }
        String extension = fileName.substring(lastDot + 1).toLowerCase(Locale.ROOT);
        String[] allowedTypes = {"jpg", "jpeg", "svg", "png", "mp4", "webp", "xml", "plain", "json"};
        for (String type : allowedTypes) {
            if (type.equals(extension)) {
                return true;
            }
        }
        return false;
    }
}
