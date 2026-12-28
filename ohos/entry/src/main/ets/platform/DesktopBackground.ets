// Form events wake the existing engine, or a single short-lived Dart host
// when no UI is attached. Completion jobs stay on disk across process death.
// Both paths use the same Dart command transaction and privacy validation.
import { common } from '@kit.AbilityKit';
import { systemDateTime } from '@kit.BasicServicesKit';
import { FlutterEngine, MethodCall, MethodChannel, MethodResult } from '@ohos/flutter_ohos';
import { DartEntrypoint } from '@ohos/flutter_ohos/src/main/ets/embedding/engine/dart/DartExecutor';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import { NativeSurfacesHandler } from './NativeSurfacesHandler';
import { desktopRequest } from './DesktopHosts';

export class DesktopBackground {
  private static live?: MethodChannel;
  private static engine?: FlutterEngine;
  private static again: boolean = false;

  static attach(channel: MethodChannel): void {
    DesktopBackground.live = channel;
    if (DesktopBackground.engine) DesktopBackground.finish(DesktopBackground.engine);
  }

  static detach(): void {
    DesktopBackground.live = undefined;
  }

  static request(context: common.Context): void {
    if (DesktopBackground.live !== undefined) {
      DesktopBackground.live.invokeMethod('desktopRefresh', null);
      return;
    }
    if (DesktopBackground.engine !== undefined) {
      DesktopBackground.again = true;
      return;
    }
    try {
      const engine = new FlutterEngine(context, null, null, null);
      DesktopBackground.engine = engine;
      engine.init(context, null, false);
      GeneratedPluginRegistrant.registerWith(engine);
      const reminders = new NativeSurfacesHandler(context,engine.getDartExecutor(),true);
      const channel = new MethodChannel(engine.getDartExecutor(), 'qinghui/native_surfaces');
      channel.setMethodCallHandler({
        onMethodCall: (call: MethodCall, result: MethodResult): void => {
          if (call.method === 'desktopDone') {
            const retry = DesktopBackground.again && DesktopBackground.live === undefined;
            DesktopBackground.again = false;
            result.success(retry);
            if (!retry) setTimeout(() => DesktopBackground.finish(engine), 0);
          } else if (call.method === 'syncReminders') {
            const plan: ESObject = call.argument('plan');
            const taskStates: ESObject = call.argument('taskStates');
            // Preserve valid snoozes while replacing the complete alarm set.
            reminders.syncReminders(plan as string,false,taskStates as string)
              .then((value:string)=>result.success(value))
              .catch(()=>result.error('reminder_failed','提醒待重试',null));
          } else if (call.method === 'desktopWidgets') {
            const raw: ESObject = call.argument('payload');
            desktopRequest(context.filesDir, raw as string, (context as common.ExtensionContext).config.fontSizeScale ?? 1)
              .then((value: string) => result.success(value))
              .catch(() => result.error('desktop_failed', '桌面操作失败', null));
          } else if (call.method === 'systemTimezone') {
            result.success(systemDateTime.getTimezoneSync());
          } else {
            result.notImplemented();
          }
        }
      });
      engine.getDartExecutor().executeDartEntrypoint(
        new DartEntrypoint(engine.getFlutterLoader().findAppBundlePath(), '', 'desktopBackground')
      );
      setTimeout(() => DesktopBackground.finish(engine), 9000);
    } catch (e) {
      if (DesktopBackground.engine) DesktopBackground.finish(DesktopBackground.engine);
    }
  }

  private static finish(engine: FlutterEngine): void {
    if (engine !== DesktopBackground.engine) return;
    DesktopBackground.engine = undefined;
    engine.destroy();
    DesktopBackground.live?.invokeMethod('desktopRefresh', null);
  }
}
