import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for Android's side of the notifications plugin.
class FakeNotifications {
  int permissionAsked = 0;
}

FakeNotifications fakeNotifications() {
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  final fake = FakeNotifications();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    switch (call.method) {
      case 'requestNotificationsPermission':
        fake.permissionAsked++;
        return true;
      case 'areNotificationsEnabled':
        return false;
      case 'initialize':
        return true;
    }
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return fake;
}
