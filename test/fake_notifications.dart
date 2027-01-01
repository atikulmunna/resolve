import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resolve/core/notifications.dart';

/// Stands in for Android's side of the notifications plugin.
class FakeNotifications {
  /// Whether Android lets the app show notifications.
  bool allowed = false;

  /// What the user answers when Android asks.
  bool willAllow = true;
  int permissionAsked = 0;

  /// Android refuses to schedule anything.
  bool broken = false;

  /// Everything that waits to be shown, by id.
  final Map<int, ({String title, String body, DateTime at, Map details})>
  scheduled = {};
}

FakeNotifications fakeNotifications({bool allowed = false}) {
  NotificationService.reset();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  final fake = FakeNotifications()..allowed = allowed;
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    switch (call.method) {
      case 'requestNotificationsPermission':
        fake.permissionAsked++;
        return fake.allowed = fake.willAllow;
      case 'areNotificationsEnabled':
        return fake.allowed;
      case 'initialize':
        return true;
      case 'cancelAll':
        fake.scheduled.clear();
      case 'zonedSchedule':
        if (fake.broken) throw PlatformException(code: 'broken');
        final args = call.arguments as Map;
        expect(args['timeZoneName'], endsWith('UTC'));
        fake.scheduled[args['id'] as int] = (
          title: args['title'] as String,
          body: args['body'] as String,
          at: DateTime.parse('${args['scheduledDateTime']}Z'),
          details: args['platformSpecifics'] as Map,
        );
    }
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return fake;
}
