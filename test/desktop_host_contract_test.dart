// Real manifests and resources must expose the same kinds as the gallery.
// This checks the packaged host contracts, not rendering by an actual launcher.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/desktop_widget.dart';
import 'package:xml/xml.dart';

void main() {
  test(
    'R01,02,03,04,06,07,17,20 native hosts fence actions and branch by supported API',
    () {
      const k = 'android/app/src/main/kotlin/com/qinghui/tasks/flutter';
      const h = 'ohos/entry/src/main/ets';
      final android = File('$k/DesktopHosts.kt').readAsStringSync();
      final harmony = File('$h/platform/DesktopHosts.ets').readAsStringSync();
      final background = File(
        '$h/platform/DesktopBackground.ets',
      ).readAsStringSync();
      expect(background, contains("call.argument('taskStates')"));
      expect(background, contains('syncReminders(plan as string,false,'));
      expect(harmony, contains('deviceInfo.sdkApiVersion >= 20'));
      expect(harmony, contains('getPublishedFormInfoById'));
      expect(harmony, isNot(contains('dimension,!added')));
      expect(harmony, contains('confirmedDesktop'));
      expect(harmony, contains('nonDesktop'));
      for (final host in [android, harmony]) {
        expect(host, contains('freeze'));
        expect(host, contains('identifyId'));
        expect(host, contains('frozen'));
        expect(host, contains('resume'));
      }
      for (final bg in [
        File('$k/DesktopBackground.kt'),
        File('$h/platform/DesktopBackground.ets'),
      ]) {
        expect(bg.readAsStringSync(), contains('syncReminders'));
      }
      expect(
        File('$h/widgets/DesktopTile.ets').readAsStringSync(),
        contains('打开确认'),
      );
      expect(
        File('$k/DesktopRenderer.kt').readAsStringSync(),
        contains('打开确认'),
      );
    },
  );

  test(
    'Android retains all existing provider ids and registers eight usable resources',
    () {
      const main = 'android/app/src/main';
      final doc = XmlDocument.parse(
        File('$main/AndroidManifest.xml').readAsStringSync(),
      );
      final hosts = doc
          .findAllElements('receiver')
          .where(
            (e) => e
                .findAllElements('action')
                .any(
                  (a) =>
                      a.getAttribute('android:name') ==
                      'android.appwidget.action.APPWIDGET_UPDATE',
                ),
          );
      expect(hosts.length, DeskKind.values.length);
      expect(
        hosts.map((e) => e.getAttribute('android:name')),
        containsAll([
          '.TodayTasksWidgetProvider',
          '.WeekCalendarWidgetProvider',
          '.QuickAddWidgetProvider',
        ]),
      );
      for (final h in hosts) {
        final xml = h
            .findElements('meta-data')
            .single
            .getAttribute('android:resource')!
            .split('/')
            .last;
        final info = XmlDocument.parse(
          File('$main/res/xml/$xml.xml').readAsStringSync(),
        ).rootElement;
        expect(info.getAttribute('android:previewLayout'), isNotNull);
        expect(h.getAttribute('android:label'), isNotNull);
      }
    },
  );
  test(
    'A11 launcher edits target an installed Qinghui host without accepting an external action',
    () {
      const main = 'android/app/src/main';
      final doc = XmlDocument.parse(
        File('$main/AndroidManifest.xml').readAsStringSync(),
      );
      final configuration = doc
          .findAllElements('activity')
          .where(
            (e) =>
                e.getAttribute('android:name') == '.DesktopConfigureActivity',
          );
      expect(configuration, hasLength(1));
      expect(
        configuration.single
            .findAllElements('action')
            .single
            .getAttribute('android:name'),
        'android.appwidget.action.APPWIDGET_CONFIGURE',
      );
      final resources = Directory('$main/res/xml')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('_widget_info.xml'));
      expect(resources, hasLength(8));
      for (final file in resources) {
        final info = XmlDocument.parse(file.readAsStringSync()).rootElement;
        expect(
          info.getAttribute('android:configure'),
          'com.qinghui.tasks.flutter.DesktopConfigureActivity',
        );
        expect(
          info.getAttribute('android:widgetFeatures')?.split('|'),
          containsAll(['reconfigurable', 'configuration_optional']),
        );
      }
      const k = '$main/kotlin/com/qinghui/tasks/flutter';
      final activity = File(
        '$k/DesktopConfigureActivity.kt',
      ).readAsStringSync();
      expect(activity, contains('AppWidgetManager.EXTRA_APPWIDGET_ID'));
      expect(activity, contains('RESULT_CANCELED'));
      expect(activity, isNot(contains('getStringExtra')));
      final host = File('$k/DesktopHosts.kt').readAsStringSync();
      expect(host, contains('getAppWidgetInfo(id)'));
      expect(host, contains('id !in ids(c, kind)'));
    },
  );
  test(
    'Form Kit keeps original names, usable ArkTS components and actual dimensions',
    () {
      const main = 'ohos/entry/src/main';
      final forms =
          jsonDecode(
                File(
                  '$main/resources/base/profile/form_config.json',
                ).readAsStringSync(),
              )['forms']
              as List;
      expect(forms.length, DeskKind.values.length);
      expect(
        forms.map((e) => e['name']),
        containsAll(['today_tasks', 'week_calendar', 'quick_add']),
      );
      for (final f in forms) {
        final source = File('$main/${f["src"]}').readAsStringSync();
        expect(source, contains('@Entry'));
        expect(f['supportDimensions'], contains(f['defaultDimension']));
        expect(f['updateEnabled'], isTrue);
      }
    },
  );
}
