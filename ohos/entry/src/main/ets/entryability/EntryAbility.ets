
import { AbilityConstant, Want } from '@kit.AbilityKit';
import { FlutterAbility, FlutterEngine } from '@ohos/flutter_ohos';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import {
  DocumentChannelHandler,
  NativeSurfacesHandler
} from '../platform/NativeSurfacesHandler';
import { DesktopBackground } from '../platform/DesktopBackground';
import { DeviceCalendarHandler } from '../platform/DeviceCalendarHandler';
import { AgentCredentialHandler } from '../platform/AgentCredentialHandler';

export default class EntryAbility extends FlutterAbility {
  private nativeSurfaces: NativeSurfacesHandler | null = null;
  private calendarHandler: DeviceCalendarHandler | null = null;
  private documentHandler: DocumentChannelHandler | null = null;
  private credentialHandler: AgentCredentialHandler | null = null;
  private pendingWant: Want | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.pendingWant = want;
    super.onCreate(want, launchParam);
    this.capturePendingWant();
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    super.onNewWant(want, launchParam);
    if (this.nativeSurfaces !== null) {
      this.nativeSurfaces.handleLaunchWant(want);
    } else {
      this.pendingWant = want;
    }
  }

  configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    GeneratedPluginRegistrant.registerWith(flutterEngine)
    this.nativeSurfaces = new NativeSurfacesHandler(
      this.context,
      flutterEngine.getDartExecutor()
    );
    DesktopBackground.attach(this.nativeSurfaces.channel);
    this.calendarHandler = new DeviceCalendarHandler(this.context, flutterEngine.getDartExecutor());
    this.documentHandler = new DocumentChannelHandler(
      this.context,
      flutterEngine.getDartExecutor()
    );
    this.credentialHandler = new AgentCredentialHandler(
      flutterEngine.getDartExecutor()
    );
    this.capturePendingWant();
  }

  onDestroy(): void {
    DesktopBackground.detach();
    super.onDestroy();
  }

  private capturePendingWant(): void {
    if (this.pendingWant !== null && this.nativeSurfaces !== null) {
      const want = this.pendingWant;
      this.pendingWant = null;
      this.nativeSurfaces.handleLaunchWant(want);
    }
  }
}
