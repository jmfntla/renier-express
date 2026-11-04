import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../config/design_tokens.dart';

/// Android only shows an incoming FCM message in the system tray by itself
/// while the app is in the background. With the app open, the message arrives
/// on [FirebaseMessaging.onMessage] and nothing is posted — which is why
/// updates used to appear in the app but never in the phone's notifications.
/// This service posts a matching local notification so both places agree.
class PushNotifications {
  PushNotifications._();

  static final _plugin = FlutterLocalNotificationsPlugin();

  /// Must match the channel declared in AndroidManifest.xml so that messages
  /// handled by the FCM SDK and the ones posted here land in the same place.
  static const _channel = AndroidNotificationChannel(
    'renier_express_alerts',
    'Delivery alerts',
    description:
        'Booking confirmations, delivery status updates and account alerts.',
    // High importance is what makes Android show the heads-up banner rather
    // than only adding a silent row to the shade.
    importance: Importance.high,
  );

  /// The status-bar icon. Android reduces it to its alpha channel, so it has to
  /// be a silhouette: the launcher icon comes out as a solid blob. Matches the
  /// default_notification_icon that background messages use in the manifest.
  static const notificationIcon = '@drawable/ic_notification';

  static bool _initialised = false;

  /// Called when the user taps a notification this service posted. The payload
  /// carries the FCM `data` map, so routing matches a tapped tray message.
  static void Function(Map<String, dynamic> data)? onSelected;

  static Future<void> initialise() async {
    if (_initialised) return;

    const settings = InitializationSettings(
      android: AndroidInitializationSettings(notificationIcon),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );

    // No platform plugin is registered under `flutter test`, and the very first
    // call throws there. Keep it non-fatal so the app (and the widget tests
    // that boot it) still come up without notifications.
    try {
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload == null || payload.isEmpty) return;
          try {
            final decoded = jsonDecode(payload);
            if (decoded is Map<String, dynamic>) {
              onSelected?.call(decoded);
            }
          } catch (error) {
            debugPrint('Could not decode notification payload: $error');
          }
        },
      );

      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_channel);

      _initialised = true;
    } catch (error) {
      debugPrint('Local notifications unavailable: $error');
    }
  }

  /// Asks for the OS-level permission. On Android 13+ this is the
  /// POST_NOTIFICATIONS runtime prompt; without it nothing reaches the tray.
  static Future<void> requestPermissions() async {
    try {
      await FirebaseMessaging.instance.requestPermission();
    } catch (error) {
      debugPrint('FCM permission request failed: $error');
    }

    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    } catch (error) {
      debugPrint('Local notification permission request failed: $error');
    }
  }

  /// Mirrors a foreground FCM message into the system tray.
  static Future<void> showForeground(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) {
      return;
    }

    final title = notification.title;
    final body = notification.body;
    if ((title == null || title.isEmpty) && (body == null || body.isEmpty)) {
      return;
    }

    await initialise();
    if (!_initialised) {
      return;
    }

    try {
      await _plugin.show(
        // A stable-per-message id keeps a re-delivered message from stacking up
        // as duplicate rows in the shade.
        id:
            message.messageId?.hashCode ??
            DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
            icon: notificationIcon,
            // Same tint as notification_accent in the manifest, which only
            // reaches background messages. Without it this row takes the
            // system's default colour.
            color: AppColors.primary,
            styleInformation: body == null
                ? null
                // Long status messages are otherwise cut to a single line.
                : BigTextStyleInformation(body),
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: jsonEncode(message.data),
      );
    } catch (error) {
      // A dropped mirror must not take down the in-app notification with it.
      debugPrint('Could not post foreground notification: $error');
    }
  }
}
