package io.gleap.gleap_sdk;

import android.app.Application;
import android.graphics.Bitmap;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;

import androidx.annotation.NonNull;
import androidx.annotation.RequiresApi;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.Base64;
import java.util.Collection;
import java.util.HashMap;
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
import io.gleap.callbacks.GleapAgentToolHandler;
import io.gleap.callbacks.GleapAgentToolResultCallback;
import io.gleap.callbacks.InitializedCallback;
import io.gleap.callbacks.CustomActionCallback;
import io.gleap.callbacks.FeedbackFlowStartedCallback;
import io.gleap.callbacks.FeedbackSendingFailedCallback;
import io.gleap.callbacks.FeedbackSentCallback;
import io.gleap.callbacks.OutboundSentCallback;
import io.gleap.callbacks.GetBitmapCallback;
import io.gleap.callbacks.BannerHeightChangedCallback;
import io.gleap.callbacks.NotificationUnreadCountUpdatedCallback;
import io.gleap.callbacks.RegisterPushMessageGroupCallback;
import io.gleap.callbacks.UnRegisterPushMessageGroupCallback;
import io.gleap.callbacks.WidgetClosedCallback;
import io.gleap.callbacks.WidgetOpenedCallback;

public class GleapSdkPlugin implements FlutterPlugin, MethodCallHandler {
    private MethodChannel channel;
    private static Application application;
    private FlutterPluginBinding flutterPluginBinding;
    private Handler uiThreadHandler = new Handler(Looper.getMainLooper());
    // False once the engine is gone: log flushes are answered right away instead of waiting for Dart.
    private volatile boolean attachedToEngine = false;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding flutterPluginBinding) {
        channel = new MethodChannel(flutterPluginBinding.getBinaryMessenger(), "gleap_sdk");
        channel.setMethodCallHandler(this);
        attachedToEngine = true;

        application = (Application) flutterPluginBinding.getApplicationContext();
        this.flutterPluginBinding = flutterPluginBinding;
    }

    private void initCustomAction() {
        Gleap.getInstance().setFeedbackFlowStartedCallback(new FeedbackFlowStartedCallback() {
            @Override
            public void invoke(String message) {
                channel.invokeMethod("feedbackFlowStarted", message);
            }
        });

        Gleap.getInstance().setWidgetOpenedCallback(new WidgetOpenedCallback() {
            @Override
            public void invoke() {
                channel.invokeMethod("widgetOpened", null);
            }
        });

        Gleap.getInstance().setWidgetClosedCallback(new WidgetClosedCallback() {
            @Override
            public void invoke() {
                channel.invokeMethod("widgetClosed", null);
            }
        });

        Gleap.getInstance().setFeedbackSentCallback(new FeedbackSentCallback() {
            @Override
            public void invoke(JSONObject jsonObject) {
                String jsonString = jsonObject.toString();
                channel.invokeMethod("feedbackSent", jsonString);
            }
        });

        Gleap.getInstance().setOutboundSentCallback(new OutboundSentCallback() {
            @Override
            public void invoke(JSONObject jsonObject) {
                String jsonString = jsonObject.toString();
                channel.invokeMethod("outboundSent", jsonString);
            }
        });

        Gleap.getInstance().setFeedbackSendingFailedCallback(new FeedbackSendingFailedCallback() {
            @Override
            public void invoke(String message) {
                channel.invokeMethod("feedbackSendingFailed", null);
            }
        });

        Gleap.getInstance().setAiToolExecutedCallback(new AiToolExecutedCallback() {
            @Override
            public void aiToolExecuted(JSONObject jsonObject) {
                String jsonString = jsonObject.toString();
                channel.invokeMethod("toolExecution", jsonString);
            }
        });

        Gleap.getInstance().setRegisterPushMessageGroupCallback(new RegisterPushMessageGroupCallback() {
            @Override
            public void invoke(String pushMessageGroup) {
                channel.invokeMethod("registerPushMessageGroup", pushMessageGroup);
            }
        });

        Gleap.getInstance().setUnRegisterPushMessageGroupCallback(new UnRegisterPushMessageGroupCallback() {
            @Override
            public void invoke(String pushMessageGroup) {
                channel.invokeMethod("unregisterPushMessageGroup", pushMessageGroup);
            }
        });

        Gleap.getInstance().setInitializedCallback(new InitializedCallback() {
            @Override
            public void initialized() {
                uiThreadHandler.post(() -> {
                    channel.invokeMethod("initialized", null);
                });
            }
        });
        
        Gleap.getInstance().registerCustomAction(new CustomActionCallback() {
            @Override
            public void invoke(String message, String shareToken) {
                uiThreadHandler.post(() -> {
                    Map<String, String> map = new HashMap<>();
                    map.put("name", message);
                    channel.invokeMethod("customActionTriggered", map);
                });
            }
        });

        Gleap.getInstance().setNotificationUnreadCountUpdatedCallback(new NotificationUnreadCountUpdatedCallback() {
            @Override
            public void invoke(int count) {
                channel.invokeMethod("notificationCountUpdated", count);
            }
        });

        Gleap.getInstance().setBannerHeightChangedCallback(new BannerHeightChangedCallback() {
            @Override
            public void invoke(int height) {
                uiThreadHandler.post(() -> channel.invokeMethod("bannerHeightChanged", height));
            }
        });
    }

    private void initialize() {
        Gleap.getInstance().setBitmapCallback(new GetBitmapCallback() {
            @Override
            public Bitmap getBitmap() {
                return flutterPluginBinding.getFlutterEngine().getRenderer().getBitmap();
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

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull Result result) {
        switch (call.method) {
            case "initialize":
                Gleap.getInstance().setApplicationType(APPLICATIONTYPE.FLUTTER);

                // The Project ID (formerly the SDK key): projectId, or the former token argument.
                String projectId = call.argument("projectId");
                if (projectId == null || projectId.isEmpty()) {
                    projectId = call.argument("token");
                }
                Gleap.initialize(projectId, application);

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
                Gleap.getInstance().startFeedbackFlow(call.argument("action"), ((Boolean) call.argument("showBackButton")));
                result.success(null);
                break;

            case "sendSilentCrashReport":
                Gleap.SEVERITY severity = Gleap.SEVERITY.MEDIUM;
                if (call.argument("severity").equals("LOW")) {
                    severity = Gleap.SEVERITY.LOW;
                } else if (call.argument("severity").equals("MEDIUM")) {
                    severity = Gleap.SEVERITY.MEDIUM;
                } else if (call.argument("severity").equals("HIGH")) {
                    severity = Gleap.SEVERITY.HIGH;
                }

                try {
                    if(call.argument("excludeData") != null) {
                        JSONObject excludeData = new JSONObject((Map) call.argument("excludeData"));
                        Gleap.getInstance().sendSilentCrashReport((String) call.argument("description"), severity, excludeData);
                    } else {
                        Gleap.getInstance().sendSilentCrashReport((String) call.argument("description"), severity);
                    }
                }catch (Exception ex) {}

                result.success(null);
                break;

            case "identify":
            case "identifyContact":
                if (call.argument("userProperties") != null) {
                    try {
                        JSONObject gleapUserProperty = new JSONObject((Map) call.argument("userProperties"));
                        GleapSessionProperties gleapUserProperties = new GleapSessionProperties();

                        if(gleapUserProperty.has("email") && !gleapUserProperty.isNull("email")) {
                            gleapUserProperties.setEmail(gleapUserProperty.getString("email"));
                        }
                        if(gleapUserProperty.has("name") && !gleapUserProperty.isNull("name")) {
                            gleapUserProperties.setName(gleapUserProperty.getString("name"));
                        }
                        if(gleapUserProperty.has("phone") && !gleapUserProperty.isNull("phone")) {
                            gleapUserProperties.setPhone(gleapUserProperty.getString("phone"));
                        }
                        if(gleapUserProperty.has("value") && !gleapUserProperty.isNull("value")) {
                            gleapUserProperties.setValue(gleapUserProperty.getDouble("value"));
                        }
                        if (gleapUserProperty.has("sla") && !gleapUserProperty.isNull("sla")) {
                            gleapUserProperties.setSla(gleapUserProperty.getDouble("sla"));
                        }
                        if(gleapUserProperty.has("plan") && !gleapUserProperty.isNull("plan")) {
                            gleapUserProperties.setPlan(gleapUserProperty.getString("plan"));
                        }
                        if(gleapUserProperty.has("companyId") && !gleapUserProperty.isNull("companyId")) {
                            gleapUserProperties.setCompanyId(gleapUserProperty.getString("companyId"));
                        }
                        if(gleapUserProperty.has("companyName") && !gleapUserProperty.isNull("companyName")) {
                            gleapUserProperties.setCompanyName(gleapUserProperty.getString("companyName"));
                        }
                        if(gleapUserProperty.has("avatar") && !gleapUserProperty.isNull("avatar")) {
                            gleapUserProperties.setAvatar(gleapUserProperty.getString("avatar"));
                        }
                        if(gleapUserProperty.has("customData") && !gleapUserProperty.isNull("customData")) {
                            gleapUserProperties.setCustomData(gleapUserProperty.getJSONObject("customData"));
                        }
                        if(call.argument("userHash") != null) {
                            gleapUserProperties.setHash(call.argument("userHash"));
                        }
                        Gleap.getInstance().identifyContact(call.argument("userId"), gleapUserProperties);

                    } catch (JSONException e) {
                        e.printStackTrace();
                    }
                } else if (call.argument("userHash") != null) {
                    // The user hash (or identity token) also goes along without user properties.
                    GleapSessionProperties gleapUserProperties = new GleapSessionProperties();
                    gleapUserProperties.setHash(call.argument("userHash"));
                    Gleap.getInstance().identifyContact(call.argument("userId"), gleapUserProperties);
                } else {
                    Gleap.getInstance().identifyContact(call.argument("userId"));
                }

                result.success(null);
                break;

            case "updateContact":
                try {
                    JSONObject gleapUserProperty = new JSONObject((Map) call.argument("userProperties"));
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
                        gleapUserProperties.setCustomData(gleapUserProperty.getJSONObject("customData"));
                    }
                    Gleap.getInstance().updateContact(gleapUserProperties);
                } catch (JSONException e) {
                    e.printStackTrace();
                }

                result.success(null);
                break;

            case "clearIdentity":
                Gleap.getInstance().clearIdentity();
                result.success(null);
                break;

            case "setUserJwt":
                Gleap.getInstance().setUserJwt((String) call.argument("token"));
                result.success(null);
                break;

            case "setSessionDuration": {
                Number milliseconds = call.argument("milliseconds");
                Gleap.getInstance().setSessionDuration(milliseconds == null ? 0L : milliseconds.longValue());
                result.success(null);
                break;
            }

            case "setAuthTokens": {
                // A null value removes the token.
                Map<String, String> tokens = new HashMap<>();
                Object rawTokens = call.argument("tokens");
                if (rawTokens instanceof Map) {
                    for (Map.Entry<?, ?> entry : ((Map<?, ?>) rawTokens).entrySet()) {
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
                                    if (channel == null) {
                                        callback.onToken(null);
                                        return;
                                    }
                                    channel.invokeMethod("requestUserJwt", null, new MethodChannel.Result() {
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
                                }
                            });
                        }
                    });
                }
                result.success(null);
                break;

            case "setLanguage":
                Gleap.getInstance().setLanguage((String) call.argument("language"));
                result.success(null);
                break;

            case "attachCustomData":
                JSONObject json = new JSONObject((Map) call.argument("customData"));

                Gleap.getInstance().attachCustomData(json);
                result.success(null);
                break;

            case "setCustomData":
                Gleap.getInstance().setCustomData((String) call.argument("key"), (String) call.argument("value"));
                result.success(null);
                break;

            case "removeCustomDataForKey":
                Gleap.getInstance().removeCustomDataForKey((String) call.argument("key"));
                result.success(null);
                break;

            case "clearCustomData":
                Gleap.getInstance().clearCustomData();
                result.success(null);
                break;

            case "setActivationMethods":
                try {
                    ArrayList<String> activationMethods = call.argument("activationMethods");
                    ArrayList<GleapActivationMethod> internalActivationMethods = new ArrayList<>();
                    for (int i = 0; i < activationMethods.size(); i++) {
                        if (activationMethods.get(i).equalsIgnoreCase("SHAKE")) {
                            internalActivationMethods.add(GleapActivationMethod.SHAKE);
                        }
                        if (activationMethods.get(i).equalsIgnoreCase("SCREENSHOT")) {
                            internalActivationMethods.add(GleapActivationMethod.SCREENSHOT);
                        }
                    }
                    // An empty list turns the activation methods off. The native SDK reads an empty
                    // array as "use the dashboard settings", NONE alone as "none".
                    if (internalActivationMethods.isEmpty()) {
                        internalActivationMethods.add(GleapActivationMethod.NONE);
                    }
                    Gleap.getInstance().setActivationMethods(internalActivationMethods.toArray(new GleapActivationMethod[internalActivationMethods.size()]));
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
                            ? new JSONArray((Collection) networkLogs)
                            : new JSONArray();
                    Gleap.getInstance().attachNetworkLogs(networkLogsArray);
                } catch (Throwable ex) {
                    System.out.println(ex);
                }

                result.success(null);
                break;

            case "trackEvent":
                JSONObject data = new JSONObject((Map) call.argument("data"));

                Gleap.getInstance().trackEvent((String) call.argument("name"), data);
                result.success(null);
                break;

            case "trackPage":
                try {
                    JSONObject body = new JSONObject();
                    body.put("page", (String) call.argument("pageName"));
                    Gleap.getInstance().trackEvent("pageView", body);
                } catch (Exception ignore) {
                }
                result.success(null);
                break;

            case "addAttachment":
                try {
                    String fileName = call.argument("fileName");
                    String base64file = call.argument("base64file");
                    if (checkAllowedEndings(fileName)) {
                        String[] splittedBase64File = base64file.split(",");
                        byte[] fileData = null;
                        if (splittedBase64File.length == 2) {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                fileData = Base64.getDecoder().decode(splittedBase64File[1]);
                            }
                        } else {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                fileData = Base64.getDecoder().decode(splittedBase64File[0]);
                            }
                        }

                        if(fileData == null) {
                            result.success(null);
                            break;
                        }

                        String mimetype = extractMimeType(base64file);
                        String[] splitted = mimetype.split("/");
                        String fileNameConcated = fileName;
                        if (splitted.length == 2 && !fileName.contains(".")) {
                            fileNameConcated += "." + splitted[1];
                        }

                        File file = new File(application.getCacheDir() + "/" + fileNameConcated);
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
                    } else {
                        throw new NotSupportedFileTypeException();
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
                Gleap.getInstance().setApiUrl((String) call.argument("url"));
                result.success(null);
                break;
            case "setFrameUrl":
                Gleap.getInstance().setFrameUrl((String) call.argument("url"));
                result.success(null);
                break;
            case "setRegion":
                Gleap.getInstance().setRegion((String) call.argument("region"));
                result.success(null);
                break;
            case "setWSApiUrl":
                Gleap.getInstance().setWSApiUrl((String) call.argument("url"));
                result.success(null);
                break;
            case "setRealtimeHost":
                Gleap.getInstance().setRealtimeHost((String) call.argument("host"));
                result.success(null);
                break;
            case "setBannerUrl":
                Gleap.getInstance().setBannerUrl((String) call.argument("url"));
                result.success(null);
                break;
            case "setModalUrl":
                Gleap.getInstance().setModalUrl((String) call.argument("url"));
                result.success(null);
                break;
            case "preFillForm":
                try{
                    if(call.argument("formData")!= null) {
                        JSONObject prefill = new JSONObject((Map) call.argument("formData"));
                        PrefillHelper.getInstancen().setPrefillData(prefill);
                    }
                }catch (Exception ex) {}
                result.success(null);
                break;

            case "isOpened":
                result.success(Gleap.getInstance().isOpened());
                break;
            case "getBannerHeight":
                result.success(Gleap.getInstance().getBannerHeight());
                break;
            case "log":
                if(call.argument("logLevel") != null) {
                    GleapLogLevel logLevel = GleapLogLevel.INFO;
                    if (call.argument("logLevel").equals("INFO")) {
                        logLevel = GleapLogLevel.INFO;
                    } else if (call.argument("logLevel").equals("WARNING")) {
                        logLevel = GleapLogLevel.WARNING;
                    } else if (call.argument("logLevel").equals("ERROR")) {
                        logLevel = GleapLogLevel.ERROR;
                    }

                    Gleap.getInstance().log((String) call.argument("message"), logLevel);
                } else {
                    Gleap.getInstance().log((String) call.argument("message"));
                }

                result.success(true);
                break;
            case "disableConsoleLog":
                Gleap.getInstance().disableConsoleLog();

                result.success(true);
                break;

            case "showFeedbackButton":
                Gleap.getInstance().showFeedbackButton(((Boolean) call.argument("visible")));

                result.success(true);
                break;

            case "openChecklists":
                Gleap.getInstance().openChecklists(((Boolean) call.argument("showBackButton")));

                result.success(true);
                break;

            case "startChecklist":
                Gleap.getInstance().startChecklist((String) call.argument("outboundId"), ((Boolean) call.argument("showBackButton")));

                result.success(true);
                break;

            case "openChecklist":
                Gleap.getInstance().openChecklist((String) call.argument("checklistId"), ((Boolean) call.argument("showBackButton")));

                result.success(true);
                break;

            case "openNews":
                Gleap.getInstance().openNews(((Boolean) call.argument("showBackButton")));

                result.success(true);
                break;

            case "openNewsArticle":
                Gleap.getInstance().openNewsArticle((String) call.argument("articleId"), ((Boolean) call.argument("showBackButton")));

                result.success(true);
                break;

            case "openFeatureRequests":
                Gleap.getInstance().openFeatureRequests(((Boolean) call.argument("showBackButton")));

                result.success(true);
                break;

            case "openHelpCenter":
                Gleap.getInstance().openHelpCenter(((Boolean) call.argument("showBackButton")));

                result.success(true);
                break;

            case "openHelpCenterArticle":
                Gleap.getInstance().openHelpCenterArticle((String) call.argument("articleId"), ((Boolean) call.argument("showBackButton")));

                result.success(true);
                break;

            case "openHelpCenterCollection":
                Gleap.getInstance().openHelpCenterCollection((String) call.argument("collectionId"), ((Boolean) call.argument("showBackButton")));

                result.success(true);
                break;

            case "askAI":
                Gleap.getInstance().askAI((String) call.argument("question"), ((Boolean) call.argument("showBackButton")));

                result.success(true);
                break;

            case "searchHelpCenter":
                Gleap.getInstance().searchHelpCenter((String) call.argument("term"), ((Boolean) call.argument("showBackButton")));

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

            case "showSurvey":
                SurveyType surveyFormat;
                switch ((String) call.argument("format")) {
                    case "survey_full":
                        surveyFormat = SurveyType.SURVEY_FULL;
                        break;
                    default:
                        surveyFormat = SurveyType.SURVEY;
                }
                Gleap.getInstance().showSurvey((String) call.argument("surveyId"), surveyFormat);
                result.success(true);
                break;

            case "setTags":
                String[] tagsArray = new String[((ArrayList<String>) call.argument("tags")).size()];

                for (int i = 0; i < ((ArrayList<String>) call.argument("tags")).size(); i++) {
                    tagsArray[i] = ((ArrayList<String>) call.argument("tags")).get(i);
                }

                Gleap.getInstance().setTags(tagsArray);
                result.success(true);
                break;

            case "setDisableInAppNotifications":
                Gleap.getInstance().setDisableInAppNotifications((Boolean) call.argument("disable"));
                result.success(true);
                break;

            case "setNotificationContainerOffset":
                try {
                    Number x = (Number) call.argument("x");
                    Number y = (Number) call.argument("y");

                    if (x != null && y != null) {
                        Gleap.getInstance().setNotificationContainerOffset(x.intValue(), y.intValue());
                    }
                } catch (Exception ignore) {
                }

                result.success(null);
                break;

            case "openConversation":
                Gleap.getInstance().openConversation(call.argument("shareToken"));
                result.success(true);
                break;

            case "openConversations":
                Gleap.getInstance().openConversations();
                result.success(true);
                break;

            case "openProtectedFileFromUrl":
                boolean willOpen = Gleap.getInstance().openProtectedFileFromUrl(call.argument("url"));
                result.success(willOpen);
                break;

            case "handlePushNotification":
                try {
                    JSONObject fcmData = new JSONObject((Map) call.argument("data"));

                    Gleap.getInstance().handlePushNotification(fcmData);
                } catch (Exception ignore) {}

                result.success(true);
                break;

            case "startBot":
                Gleap.getInstance().startBot(call.argument("botId"), call.argument("showBackButton"));
                result.success(null);
                break;

            case "startClassicForm":
                Gleap.getInstance().startClassicForm(call.argument("formId"), call.argument("showBackButton"));
                result.success(null);
                break;

            case "startConversation":
                Gleap.getInstance().startConversation(call.argument("showBackButton"));
                result.success(null);
                break;

            case "setNetworkLogsBlacklist":
                try {
                    ArrayList<String> blacklist = call.argument("blacklist");
                    if (blacklist == null) {
                        blacklist = new ArrayList<>();
                    }
                    Gleap.getInstance().setNetworkLogsBlacklist(blacklist.toArray(new String[0]));
                } catch (Exception ex) {
                    System.out.println(ex);
                }
                result.success(null);
                break;

            case "setNetworkLogPropsToIgnore":
                try {
                    ArrayList<String> propsToIgnore = call.argument("networkLogPropsToIgnore");
                    if (propsToIgnore == null) {
                        propsToIgnore = new ArrayList<>();
                    }
                    Gleap.getInstance().setNetworkLogPropsToIgnore(propsToIgnore.toArray(new String[0]));
                } catch (Exception ex) {
                    System.out.println(ex);
                }
                result.success(null);
                break;

            case "setEnvDataPropsToIgnore":
                String[] envDataPropsToIgnoreArray = new String[((ArrayList<String>) call.argument("envDataPropsToIgnore")).size()];

                for (int i = 0; i < ((ArrayList<String>) call.argument("envDataPropsToIgnore")).size(); i++) {
                    envDataPropsToIgnoreArray[i] = ((ArrayList<String>) call.argument("envDataPropsToIgnore")).get(i);
                }

                Gleap.getInstance().setEnvDataPropsToIgnore(envDataPropsToIgnoreArray);
                result.success(true);
                break;

            case "setDisableEnvData":
                Gleap.getInstance().setDisableEnvData((Boolean) call.argument("disable"));
                result.success(true);
                break;

            case "setColorScheme":
                Gleap.getInstance().setColorScheme(
                        (String) call.argument("colorScheme"),
                        (String) call.argument("lightBackgroundColor"),
                        (String) call.argument("darkBackgroundColor"));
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
                    final String toolName = call.argument("name");
                    Gleap.getInstance().registerAgentTool(toolName, new GleapAgentToolHandler() {
                        @Override
                        public void execute(JSONObject params, final GleapAgentToolResultCallback callback) {
                            uiThreadHandler.post(new Runnable() {
                                @Override
                                public void run() {
                                    if (channel == null) {
                                        callback.onResult("Tool execution failed: bridge error.");
                                        return;
                                    }

                                    Map<String, Object> args = new HashMap<>();
                                    args.put("name", toolName);
                                    args.put("params", params != null ? params.toString() : "{}");

                                    channel.invokeMethod("agentToolExecution", args, new MethodChannel.Result() {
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
                Gleap.getInstance().setTicketAttribute(call.argument("key"), call.argument("value"));
                result.success(null);
                break;

            case "unsetTicketAttribute":
                Gleap.getInstance().unsetTicketAttribute(call.argument("key"));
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
        channel.setMethodCallHandler(null);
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
        if (!matcher.find())
            return "";
        return matcher.group(1).toLowerCase();
    }

    private boolean checkAllowedEndings(String fileName) {
        String[] fileType = fileName.split("\\.");
        String[] allowedTypes = {"jpeg", "svg", "png", "mp4", "webp", "xml", "plain", "xml", "json"};
        if (fileType.length <= 1) {
            return false;
        }
        boolean found = false;
        for (String type : allowedTypes) {
            if (type.equals(fileType[1])) {
                found = true;
            }
        }

        return found;
    }
}
