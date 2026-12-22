## 20.0.1
Fix: `setActivationMethods` with an empty list turns shake and screenshot off (iOS and Android), as its name says. Before, it used the dashboard settings.
Updated native iOS dependency to 20.0.1
Updated native Android dependency to 20.0.1

## 20.0.0
All Gleap SDKs move to 20.0.0 together. There are no breaking changes: updating from 19.x needs no code changes.
With the native SDKs 20.0.0:
Console logs also mask a value named only `token`, such as `token=abc123` or `{"token":"abc123"}`. Lines such as `Unexpected token: }`, `token: 5` and `Failed to get token: IOException` stay readable.
Fix (iOS): a password, token or other secret printed from a Swift optional, such as `password: Optional("...")`, is masked.
Fix (iOS): the chat button and the notifications show at the bottom right when the project has no button position saved. Before, the button stuck to the left edge.
Fix (Android): screen readers read the chat button as "Feedback" when the project has no button text saved. Before, they read "null".
Updated native iOS dependency to 20.0.0
Updated native Android dependency to 20.0.0

## 19.13.0
Network logs: more credential headers are always masked (`x-api-key`, `api-key`, `x-auth-token`, `x-access-token`, `x-csrf-token`, `x-xsrf-token`, `x-session-token`, `x-amz-security-token`, `api-token` and Gleap's own session headers).
Network logs: user names and passwords in urls become `***`, and the values of `token`, `access_token`, `id_token`, `refresh_token`, `api_key`, `apikey`, `password`, `secret`, `jwt`, `x-amz-security-token`, `x-amz-signature` and `sig` become `[REDACTED]`, in the query and in the fragment.
Network logs: ignored props also match the last part of a bracketed name (`user[password]`), blacklist entries match regardless of case, and a JSON body cut at the size limit masks the whole value of an ignored key, objects and arrays included.
Fix (Android): callbacks from the native SDK reach Dart on the main thread, and a second Flutter engine (a background isolate or add-to-app) that shuts down no longer removes the listeners, the JWT provider and the log hand-over of the app's engine. The same holds on iOS.
Fix (Android, iOS): missing or null arguments no longer reach the native SDK.
Fix (Android): `addAttachment` works on Android 7 and older, accepts `.jpg` and upper-case extensions, and a file name can no longer point outside the app's cache folder. iOS accepts a `data:...;base64,` prefix.
Fix (web): listeners also register when the JavaScript SDK loads after the plugin, and `stopNetworkLogging` also stops the JavaScript SDK's network logger where it has `stopNetworkLogger`.
`isOpened` and `isUserIdentified` return false instead of throwing when a platform answers nothing.
`GleapUserProperty` comes with `package:gleap_sdk/gleap_sdk.dart`; the import of its own file keeps working.
With the native SDKs 19.13.0:
Console logs mask passwords, access tokens, API keys, authorization values, JWTs, tokens in URLs and private keys as `[REDACTED]`.
Fix (iOS): `print` lines reach reports again, also in tickets sent from the Messenger.
Android: a window with `FLAG_SECURE` is completely black in bug report screenshots, replays and silent crash reports too, so bug reports from such a screen show no content.
Reports carry more device context (memory, CPU, thermal state, network, orientation, time zone). Android tablets report the device type `tablet` instead of `mobile`; audience rules on the device type see them as tablets.
The screenshot in a bug form shows the app without the chat button, and screen readers find the button by name.
Fix (iOS): events tracked before `clearIdentity` are no longer sent with the next user's session, and replays go on after Control Center, an alert or Face ID.
Updated native iOS dependency to 19.13.0
Updated native Android dependency to 19.13.0

## 19.12.0
All Gleap SDKs now share one version number; this release follows 19.5.1.
With the native SDKs 19.12.0 (no Dart changes needed):
Reply buttons under a chat message's notification. A proactive chat message can carry up to three buttons, set up per message in the dashboard; a tap sends the button's text as the contact's reply and opens the conversation, opens a link, or closes the card.
Notification cards show the whole chat message instead of two lines (a very long one ends with an ellipsis), a sender without a picture shows their initials, and a news notification shows the article's preview text under its title. The cards fit the screen in every orientation, on tablets and on foldables.
App version on the contact: session start sends the app's version and build, so audience rules in the dashboard can target contacts by app version.
Protected conversation files open in the app: a file from a conversation with authenticated files is downloaded with the session's file access and shown in the app (QuickLook on iOS, the viewer app or the share sheet on Android).
Fix (iOS): a logout while a session answer was being handled could bring the user who logged out back.
iOS: `identify` now calls the native `identifyContact` instead of the deprecated `identifyUserWith`; the behaviour is the same.
CocoaPods: Gleap iOS SDK versions after 19.5.1 are not on CocoaPods trunk (read-only since December 2, 2026). Apps on CocoaPods add `pod 'Gleap', :git => 'https://github.com/GleapSDK/Gleap-iOS-SDK.git', :tag => '19.12.0'` to the Runner target (see README); Swift Package Manager apps need nothing.
Updated native iOS dependency to 19.12.0
Updated native Android dependency to 19.12.0

## 19.5.1
Documentation only: README, package description and doc comments name the Project ID (Settings → Project → General) and sign users in with `setUserJwt`. No code changes.

## 19.5.0
The key `Gleap.initialize` takes is now called **Project ID** (formerly "SDK key" / "API key"). The value is the same and every existing key keeps working; nothing needs to change in your app.
New: `Gleap.initialize(projectId: 'YOUR_PROJECT_ID')`. `token:` keeps working and is marked `@Deprecated`. The Project ID is in the Gleap dashboard under Settings → Project → General. The plugin passes it to the native `initializeWithProjectId:` (iOS, falling back to `initializeWithToken:` on older native SDKs) and `Gleap.initialize(String, Application)` (Android), and to `Gleap.initialize(projectId)` of the JavaScript SDK on web.
Fix: `setUserJwtProvider` now installs the method channel handler itself, so the provider answers the native SDK's token requests even when the Dart `initialize` has not run in this engine (the SDK was initialized natively, or after a hot restart). Setting the provider before or after `initialize` both work.
With the native SDKs 19.5.0, the `setUserJwtProvider` provider also restores the signed session after an app restart.
Updated native iOS dependency to 19.5.0
Updated native Android dependency to 19.5.0

## 19.4.0
Customer identity: `Gleap.setUserJwt(token:)`, `Gleap.setUserJwtProvider(provider:)` and `Gleap.setAuthTokens(tokens:)` wrap the native SDK methods on Android and iOS and the JavaScript SDK on web. `setUserJwt` identifies the user with one HS256 JWT signed by your backend (the token is the whole identify, kept in memory only); `setAuthTokens` stores per-user tokens for API tools on the signed contact (a `null` value removes one). The provider runs in Dart: the native (or JavaScript) SDK asks for a token when the current one expired or expires within 5 minutes and keeps the rules (one call at a time, 10 second timeout, 30 second pause after a failure); a thrown error or `null` counts as a failure. Needs native SDKs with these methods (the next synchronized native release) and, on web, a JavaScript SDK with them.
Fix: `identify` / `identifyContact` dropped the `userHash` when `userProperties` was null; the hash is now sent with or without user properties (on Android too). New: `Gleap.setSessionDuration(milliseconds:)` shortens the signed session (the project's maximum applies); on web it goes to the JavaScript SDK's `initialize` option and `Gleap.setSessionDuration`.

Updated native iOS dependency to 19.4.0
Updated native Android dependency to 19.4.0

## 19.3.1
Updated native iOS dependency to 19.3.1
Updated native Android dependency to 19.3.1

## 19.3.0
Inline banners on Android and iOS can push the app down instead of covering it, like on the web. Wrap the app in `GleapBannerArea` (for example `MaterialApp(builder: (context, child) => GleapBannerArea(child: child!))`): while an inline banner is shown, the app moves down by the banner's height (animated) and its top safe-area padding shrinks by the same amount, since the banner covers the status bar. Floating banners still float above the app. `Gleap.bannerHeight` is a `ValueListenable<double>` with the current height in logical pixels for custom layouts.
Updated native iOS dependency to 19.3.0
Updated native Android dependency to 19.3.0

## 19.2.4
Android: the realtime socket opens and closes far less often (no reconnect on a network change or an unchanged identify, closed with 1001 after 10 s in the background, backoff reset only after a healthy socket); see the Android SDK 19.2.4 notes.
Updated native iOS dependency to 19.2.4
Updated native Android dependency to 19.2.4

## 19.2.3
iOS: the realtime socket opens and closes far less often and closes cleanly (close codes 1000/1001 instead of none, one socket per session start and identify, backoff after errors, closed in the background); see the iOS SDK 19.2.3 notes.
Updated native iOS dependency to 19.2.3
Updated native Android dependency to 19.2.3

## 19.2.2
iOS: sending a form or bug report no longer freezes the app for seconds (no loading state after Submit, late thank-you screen); see the iOS SDK 19.2.2 notes.
Updated native iOS dependency to 19.2.2
Updated native Android dependency to 19.2.2

## 19.2.1
Updated native iOS dependency to 19.2.1
Updated native Android dependency to 19.2.1

## 19.2.0
Updated native iOS dependency to 19.2.0
Updated native Android dependency to 19.2.0
Surveys 2.0: the feedback sent and outbound sent callbacks (and on Android feedback will be sent) now also fire when a Surveys 2.0 survey is completed in the native SDKs, with the survey's answers; server-triggered surveys keep their resume data, and full-screen and card surveys look right on Android (native SDK 19.2.0).

## 19.1.0
Updated native iOS dependency to 19.1.0
Updated native Android dependency to 19.1.0
New `Gleap.setCaptureEnabled(enabled: ...)` and `Gleap.setRemoteLogCollectionEnabled(enabled: ...)` for capture requests: in-app screenshots and screen recordings that workflows, AI agents and teammates ask for in a conversation, and background log collection (on the web through the JavaScript SDK). Network logs from Dart are handed to the native SDK before it collects logs for a request.

## 19.0.1
Added `Gleap.openProtectedFileFromUrl(url: ...)` to open the conversation of a protected file from an emailed file link.
(With "Require authenticated file access", email replies link attachments to your customer application URL with a `gleapFile` query parameter. Pass the link that opened the app, e.g. from app_links or uni_links; it returns true if the link carries a Gleap file reference, and the conversation opens once the user is identified with a user hash (`identifyContact` with `userHash`). On web the JavaScript SDK opens `?gleapFile=` links on page load by itself, so it returns false there)
Native iOS and Android dependencies stay on 19.0.0

## 19.0.0
iOS: Swift Package Manager is now the recommended setup; CocoaPods is still supported.
(CocoaPods trunk becomes read-only on December 2, 2026. The plugin's `Package.swift` pulls the Gleap iOS SDK from GitHub (`from: "19.0.0"`) and now follows Flutter's current plugin layout: it depends on the `FlutterFramework` package and the public header moved to `include/gleap_sdk/`. Flutter uses it when Swift Package Manager is on, which is the default from Flutter 3.44; it needs Flutter 3.41 or newer (the `FlutterFramework` package), on 3.41 to 3.43 turn it on with `flutter config --enable-swift-package-manager`. Older Flutter versions, or Swift Package Manager turned off, keep using the podspec as before (the Flutter minimum stays 3.19; apps that turned Swift Package Manager on with Flutter 3.24 to 3.40 turn it off again or upgrade Flutter to 3.41+). iOS deployment target 15.0 as before. CocoaPods apps that upgrade run `pod update Gleap gleap_sdk` once; for Gleap iOS SDK versions released after December 2, 2026 they add `pod 'Gleap', :git => 'https://github.com/GleapSDK/Gleap-iOS-SDK.git', :tag => '<version>'` to their Podfile, see README → iOS installation. Both use the same sources in `ios/gleap_sdk/Sources/gleap_sdk/`)
Updated native iOS dependency to 19.0.0
Updated native Android dependency to 19.0.0
Added `Gleap.setColorScheme(colorScheme: 'auto' | 'light' | 'dark', lightBackgroundColor: ..., darkBackgroundColor: ...)` to switch the widget between dark and light mode. It overrides the color scheme set in the Gleap dashboard (only when "Adapt to dark / light mode" is enabled there).
(`auto` follows the device appearance on Android and iOS and the page theme on web; apps with their own in-app theme toggle should pass `light` / `dark` explicitly, e.g. from `Theme.of(context).brightness`, and call it again when the theme changes. Before the first call the dashboard setting applies. In dark mode the widget uses the dark mode colors, logo, header image and composer glow set in the Gleap dashboard; without dark colors it keeps its normal colors. `lightBackgroundColor` / `darkBackgroundColor` override the background in light / dark mode. Can be called before or after `Gleap.initialize` and applies live)
Web: requires the Gleap JavaScript SDK 19.0.0 or newer. To call `setColorScheme` before the JavaScript SDK has loaded, use the updated loader snippet from the README (adds it to the pre-load queue, together with methods that were missing there: `updateContact`, `startClassicForm`, `startConversation`, `openChecklists`, `openChecklist`, `startChecklist`, `setTicketAttribute`, `unsetTicketAttribute`, `clearTicketAttributes`, `registerAgentTool`, `startNetworkLogger`, `setNetworkLogsBlacklist`, `setNetworkLogPropsToIgnore` and `setDisableInAppNotifications`).
Added `Gleap.logNetworkRequest(networkLog)` for logging network requests one by one (used by the Gleap http and dio interceptors 2.0). All logged requests share one buffer with the newest 30 entries, so several interceptors no longer overwrite each other, and the list is handed to the native SDK at most every 500 ms instead of on every request. `Gleap.attachNetworkLogs` still replaces the list.
Added `Gleap.startNetworkLogging()` / `Gleap.stopNetworkLogging()` to switch network logging on and off from the app, also against the network logs setting in the dashboard (without them nothing changes). After `stopNetworkLogging`, `logNetworkRequest` and `attachNetworkLogs` (and with them the Gleap http and dio interceptors) ignore new requests on all platforms; requests logged before stay attached.
(iOS: also starts / stops the native recording of every NSURLSession request, e.g. made by native plugins or `cupertino_http`; an explicit stop also applies once the config has loaded. Web: `startNetworkLogging` also starts the JavaScript SDK's network logger for fetch and XMLHttpRequest, which the JavaScript SDK can't stop, so on web `stopNetworkLogging` only stops the requests logged from Dart)
Network log entries now have the same shape as in the other Gleap SDKs: the request start date in ISO-8601 UTC, the duration in whole milliseconds, Map and List bodies as JSON (instead of Dart's `{a: b}` syntax), bodies capped at 150 KB with a truncation note, response headers, and an `errorText` for requests that failed without a response (new `headers` and `errorText` on `GleapNetworkResponse`).
`setNetworkLogPropsToIgnore` and `setNetworkLogsBlacklist` now also apply in Dart before the logs leave the app: matching headers, JSON keys (at any depth; `user.password` also works as a path), form fields and url query parameters are removed (case-insensitive), authorization and cookie headers are always masked, and requests to gleap.io / gleap.ai are never logged. Each call replaces the previous list.
Fixed `await Gleap.attachNetworkLogs(...)` never completing on iOS, and `setNetworkLogsBlacklist`, `setNetworkLogPropsToIgnore`, `preFillForm`, `startBot`, `startClassicForm` and `startConversation` (and `addAttachment` with an unreadable file) never completing on Android.
Android: attached network logs keep their date and method (HEAD, OPTIONS etc. no longer fail), one incomplete entry no longer drops the whole list, and attaching replaces the previous list instead of adding duplicates.
Android: `openChecklist` started the checklist instead of opening it, `getIdentity` returned the contact's `value` as its `sla`, and `getIdentity` returned an empty identity instead of `null` when there is none (as on iOS and web).
Web: `showBackButton` was ignored by `startConversation`, `startBot` and `startClassicForm`.
Web: network logs logged before the JavaScript SDK has loaded are handed over once it is initialized instead of throwing.

## 18.1.0
Updated native iOS dependency to 18.1.0
Updated native Android dependency to 18.1.0
Added `Gleap.setEnvDataPropsToIgnore(propsToIgnore: [...])` to drop individual env data fields and `Gleap.setDisableEnvData(disable: true)` to stop collecting env data entirely.
(env data keys are exact and case-sensitive, e.g. `deviceName`, `batteryLevel`, `currentUrl`; each `setEnvDataPropsToIgnore` call replaces the previous list and an empty list resets it; both can be called before or after `Gleap.initialize` and apply to the next ticket)
Web: requires the Gleap JavaScript SDK 18.1.0 or newer. To call the new methods before the JavaScript SDK has loaded, use the updated loader snippet from the README (adds them to the pre-load queue).

## 18.0.0
No breaking changes: major version aligned across all Gleap SDKs for the data-region release. Without `Gleap.setRegion` the SDK behaves exactly as 17.x (EU hosts).
Updated native iOS dependency to 18.0.0
Updated native Android dependency to 18.0.0
Added data regions: `Gleap.setRegion(region: 'eu' | 'us')` (call before `Gleap.initialize`) sets the API url, the websocket API url and the realtime host for the region at once. The default region stays `eu`.
(eu: `api.gleap.io`, `ws.gleap.io`, `sockets.gleap.io`; us: `api.us.gleap.ai`, `ws.us.gleap.ai`, `sockets.us.gleap.ai`; the static widget hosts are global and never changed by `setRegion`)
Added manual host setters `Gleap.setWSApiUrl(url:)`, `Gleap.setRealtimeHost(host:)`, `Gleap.setBannerUrl(url:)` and `Gleap.setModalUrl(url:)` next to the existing `setApiUrl` / `setFrameUrl`. A manual setter called after `setRegion` overrides that single host.
Web: requires the Gleap JavaScript SDK 18.0.0 or newer and the updated loader snippet from the README (adds the new methods to the pre-load queue).
iOS Swift Package Manager: the Gleap-iOS-SDK package requirement is now `from: "18.0.0"`.

## 17.0.1
Updated native Android dependency to 17.0.1
(fixes an IllegalStateException crash from the chat image cache when the app is backgrounded after a cached image was released; memory-trim callbacks can no longer take the host app down)
Native iOS dependency stays on 17.0.0 (unaffected)

## 17.0.0
Updated native iOS dependency to 17.0.0
Updated native Android dependency to 17.0.0
(Android: remote images are now downsampled to their destination size and served from a memory-pressure-aware cache, replacing the manual full-size bitmap decodes flagged by Google Play's new Android Vitals bitmap-optimization advisory; both platforms: calling setLanguage() after initialize() now reloads the widget config, so server-translated copy switches language immediately)

## 16.4.5
Updated native iOS dependency to 16.4.5
Updated native Android dependency to 16.4.5
(redesigned in-app notifications: contained cards with the sender and time inside the card, a collapsible notification stack, and the rounded-square bot avatar — matching the JavaScript SDK)

## 16.4.3
Updated native iOS dependency to 16.4.3
(fixes info cards scrolling in two places at once, and flickering in portrait, when the content is taller than the screen)
Native Android dependency stays on 16.4.2 (unaffected)

## 16.4.2
Updated native iOS dependency to 16.4.2
Updated native Android dependency to 16.4.2
(shows the app background while the widget is loading and raises the attachment file size limit)

## 16.4.0
Updated native iOS dependency to 16.4.0
Updated native Android dependency to 16.4.0
(fixes Gleap not responding when the app is launched without an internet connection)

## 15.4.0
Updated native iOS dependency to 15.4.0
Updated native Android dependency to 15.4.0

## 15.3.4
Updated native iOS dependency to 15.3.4 (fixes the feedback button disappearing after launch on iOS in apps where the key window changes)

## 15.3.1
Raised Android compileSdkVersion to 34
Added Swift Package Manager support for iOS

## 15.3.0
Updated native iOS dependency to 15.3.0
Updated native Android dependency to 15.3.0

## 15.2.7
Updated native iOS dependency to 15.2.5

## 15.2.6
Updated native Android dependency to 15.2.6

## 15.2.5
Updated native Android dependency to 15.2.5

## 15.2.4
Updated native iOS dependency to 15.2.3

## 15.2.3
Updated native Android dependency to 15.2.3

## 15.2.2
Updated native Android dependency to 15.2.2
Updated native iOS dependency to 15.2.1

## 15.2.1
Updated native Android dependency to 15.2.1

## 15.2.0
Added setNotificationContainerOffset
Updated native iOS dependency to 15.2.0
Updated native Android dependency to 15.2.0

## 15.0.2
Updated native Android dependency to 15.0.2

## 15.0.1
Updated native iOS dependency to 15.0.1
Updated native Android dependency to 15.0.1

## 15.0.0
Updated native iOS dependency to 15.0.0
Updated native Android dependency to 15.0.0
Added askAI to directly ask Kai a question by code.

## 14.8.3
Updated native Android dependency to 14.8.4

## 14.8.2
Updated native Android dependency to 14.8.3

## 14.8.1
Updated native Android dependency to 14.8.2

## 14.8.0
Updated native iOS dependency to 14.8.0
Updated native Android dependency to 14.8.0

## 14.7.6
Updated native iOS dependency to 14.7.6
Updated native Android dependency to 14.7.6

## 14.7.5
Updated native iOS dependency to 14.7.5
Updated native Android dependency to 14.7.5

## 14.7.2
Updated native iOS dependency to 14.7.1
Updated native Android dependency to 14.7.3

## 14.7.1
Updated native Android dependency to 14.7.1
Fixed issue with banners on Android

## 14.7.0
Updated native iOS dependency to 14.7.0
Updated native Android dependency to 14.7.0

## 14.6.5
Updated native iOS dependency to 14.6.5
Updated native Android dependency to 14.6.5

## 14.6.2
Updated native iOS dependency to 14.6.2
Updated native Android dependency to 14.6.3

## 14.6.1
Updated native iOS dependency to 14.6.1
Updated native Android dependency to 14.6.1

## 14.6.0
Updated native iOS dependency to 14.6.0
Updated native Android dependency to 14.6.0

## 14.5.0
Added avatar to GleapUserProperty
Updated native iOS dependency to 14.5.0
Updated native Android dependency to 14.5.0

## 14.2.2
Added lang to GleapUserProperty
Updated native iOS dependency to 14.2.2
Updated native Android dependency to 14.2.5

## 14.2.0
Updated native iOS dependency to 14.2.0
Updated native Android dependency to 14.2.0

## 14.1.2
Updated native Android dependency to 14.1.3

## 14.1.1
Updated native Android dependency to 14.1.1

## 14.1.0
Updated native iOS dependency to 14.1.0
Updated native Android dependency to 14.1.0
Added unsetTicketAttribute, clearTicketAttributes

## 14.0.5
Updated native iOS dependency to 14.0.5
Updated native Android dependency to 14.0.5

## 14.0.3
Updated native iOS dependency to 14.0.4
Updated native Android dependency to 14.0.2
Included PRs from @importRyan (Many thanks for contributing!)

## 14.0.2
Updated native dependencies to 14.0.1

## 14.0.1
Fixed issue with updateContact

## 14.0.0
Updated native dependencies to 14.0.0
Added outbound-sent delegate

## 13.9.1
Increased Android compileSdkVersion to 33

## 13.9.0
Updated native dependencies
Improvements for Flutter web
Added openConversations

## 13.8.1
Updated native dependencies

## 13.8.0
Added SLA property to Gleap user

## 13.7.1
Updated native dependencies

## 13.7.0
Updated native dependencies
Added executionType to AI tools

## 13.6.1
Updated native dependencies

## 13.5.0
Updated native dependencies
Added setAiTools, setTicketAttribute

## 13.2.3
Fixed issue with Flutter web

## 13.2.2
Updated native dependencies

## 13.2.1
Updated native dependencies
Added identifyContact, updateContact, setNetworkLogsBlacklist as well as setNetworkLogPropsToIgnore

## 13.1.0
Updated native dependencies
Added startClassicForm & startConversation as well as notificationCountUpdated callback.

## 13.0.1
Fixed a bug with Android 14 & activity singleInstance mode.

## 13.0.0
Updated native dependencies
Fixed a bug with Android & activity singleInstance mode.

## 12.1.0
Updated native dependencies
Introducing checklists to create amazing onboarding experiences

## 12.0.2
Updated native dependencies

## 12.0.1
Updated native dependencies
Introduced websocket communication for outbound messages (like surveys, chat messages, banners, ...)
Performance improvements & bug fixes

## 11.2.1
Updated iOS SDK

## 11.2.0
Updated iOS SDK
Updated Android SDK

## 11.1.5
Updated iOS SDK

## 11.1.4
Updated iOS SDK

## 11.1.3
Updated iOS SDK

## 11.1.2
Added Banners feature, Updated native SDKs

## 11.0.1
Updated docs

## 11.0.0
Improved translations, Updated native SDKs

## 10.0.2
Updated Android SDK

## 10.0.1
Added startBot
Updated native SDKs

## 10.0.0
Updated native SDKs

## 9.0.4
Updated iOS SDK

## 9.0.3
Updated Android SDK

## 9.0.2
Updated native SDKs
Added handlePushNotification and openConversation

## 9.0.1
Updated Android SDK

## 9.0.0
Updated native SDKs to v9.
Contains no breaking changes to the previous v8.6.1.

## 8.6.1
Added setDisableInAppNotifications
Updated native SDKs

## 8.6.0
Added setTags
Updated native SDKs

## 8.5.2
Bumped native Android version to 8.5.3.

## 8.5.1
Added showSurvey
Updated native SDKs

## 8.5.0
Added register Push-Notification callbacks
Updated native SDKs

## 8.4.5
Bumped native Android version to 8.4.7.

## 8.4.4
Bumped native Android version to 8.4.5.

## 8.4.3
Bumped native Android version to 8.4.4.

## 8.4.2
Added custom page tracking
Added custom data as optional user properties

## 8.4.1
Moved openHelpCenterCollection to named params

## 8.4.0
Updated native dependencies to 8.4.0 (iOS, Android & Web)
Added help center capabilities
Improved feature request portal
Improved news capabilities

## 8.2.3
Updated Android SDK

## 8.2.2
Updated native SDKs

## 8.2.1
Updated native SDKs

## 8.2.0
Updated native SDKs

## 8.0.6
Added isUserIdentified & getIdentity

## 8.0.5
Added feature requests capabilities

## 8.0.4
Added news capabilities

## 8.0.3
Updated Android SDK

## 8.0.2
Minor bug fixes for Android

## 8.0.1
Minor bug fixes
Upated changelog

## 8.0.0
Introduction of our new live-chat
Feedback button support
Improved surveys, chat messages & outbound emails
Ability to view last conversations
Introduction of office hours
Bug fixes & stability improvements

## 7.0.16
Made Gleap compatible with Android Nougat and below

## 7.0.15
Updated native SDK's, removed Android Oreo as minimum version

## 7.0.14
Added web support for attachNetworkLogs

## 7.0.13
Updated Android SDK

## 7.0.12
Updated native SDK's

## 7.0.11
Added phone number to GleapUserProperty

## 7.0.10
Updated Android SDK

## 7.0.9
Fixed issue with null properties in identify

## 7.0.8
Updated native SDK's, Added value to user property

## 7.0.7
Updated Android SDK

## 7.0.6
Updated Android SDK

## 7.0.5
Updated Android SDK

## 7.0.4
Added custom logs for web, added disableConsoleLogs

## 7.0.3
Added custom logging

## 7.0.2
Updated readme

## 7.0.1
Added Flutter v2 support

## 7.0.0
Upgraded to widget v7

## 6.4.8
Adjust minimum iOS version

## 6.4.7
Fixed null-safety warnings

## 6.4.6
Added sendSilentBugReportWithType method

## 6.4.4
Updated native SDK's, added registerListener function, added deprecated notice to old listener

## 6.4.3
Added setActivationMethods function

## 6.4.2
Improved GleapNetworkLog serialization

## 6.4.1
Updated Android SDK

## 6.4.0
Updated native SDK's

## 6.3.10
Updated native SDK's

## 6.3.9
Fixed bug with network logs in web

## 6.3.8
Initialize web via dart

## 6.3.7
Fixed Android bug with firebase_messaging package

## 6.3.6
Updated Android SDK

## 6.3.5
Fixed bug with network request toJson() function

## 6.3.4
Updated Android SDK, fixed bug with web focus lock

## 6.3.3
Updated iOS SDK

## 6.3.2
Updated Android SDK

## 6.3.1
Fixed issue with network logs

## 6.3.0
Updated native SDKs

## 6.2.3
Improved native SDKs

## 6.2.2
Improved network logging

## 6.2.1
Added network logs

## 6.2.0
Added Surveys

## 6.1.0
Required feedbackAction in startFeedbackFlow, added open widget method

## 6.0.5
Language code parameter as string

## 6.0.4
Improved Web SDK

## 6.0.3
Added Web SDK

## 6.0.2
Updated Android SDK version

## 6.0.1
Bug fixes

## 6.0.0
Gleap
