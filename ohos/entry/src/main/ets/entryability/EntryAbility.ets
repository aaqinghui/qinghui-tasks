
import { AbilityConstant, Want } from '@kit.AbilityKit';
import { FlutterAbility, FlutterEngine } from '@ohos/flutter_ohos';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import {
  DocumentChannelHandler,
  NativeSurfacesHandler
} from '../platform/NativeSurfacesHandler';

export default class EntryAbility extends FlutterAbility {
  private nativeSurfaces: NativeSurfacesHandler | null = null;
  private documentHandler: DocumentChannelHandler | null = null;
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
    this.documentHandler = new DocumentChannelHandler(
      this.context,
      flutterEngine.getDartExecutor()
    );
    this.capturePendingWant();
  }

  private capturePendingWant(): void {
    if (this.pendingWant !== null && this.nativeSurfaces !== null) {
      const want = this.pendingWant;
      this.pendingWant = null;
      this.nativeSurfaces.handleLaunchWant(want);
    }
  }
}
