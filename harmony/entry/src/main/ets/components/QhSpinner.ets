import { AnimatorResult } from '@kit.ArkUI';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { qhRoleColors } from '../theme/AppearanceTheme';

@ComponentV2
export struct QhSpinner {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param dark: boolean = false;
  @Param diameter: number = QhInteractionRules.spinnerDiameter;
  @Param strokeWidth: number = QhInteractionRules.spinnerStrokeWidth;
  @Param color: string = '';

  private context: CanvasRenderingContext2D =
    new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private animator?: AnimatorResult;
  private angle: number = 0;

  aboutToDisappear(): void {
    this.stop();
  }

  private start(): void {
    this.stop();
    const run = this.getUIContext().createAnimator({
      begin: 0,
      end: 360,
      duration: QhInteractionRules.spinnerCycleMillis,
      easing: 'linear',
      delay: 0,
      fill: 'forwards',
      direction: 'normal',
      iterations: -1
    });
    this.animator = run;
    run.onFrame = (value: number) => {
      if (this.animator !== run) {
        return;
      }
      this.angle = value;
      this.draw();
    };
    run.play();
  }

  private stop(): void {
    const current = this.animator;
    this.animator = undefined;
    current?.cancel();
  }

  private draw(): void {
    const center = this.diameter / 2;
    const radius = Math.max(0, (this.diameter - this.strokeWidth) / 2);
    this.context.clearRect(0, 0, this.diameter, this.diameter);
    this.context.lineWidth = this.strokeWidth;
    this.context.lineCap = 'round';
    this.context.strokeStyle = this.color.length > 0
      ? this.color
      : qhRoleColors(this.dark, this.appearancePage, 'progress').primary;
    this.context.beginPath();
    const start = this.angle * Math.PI / 180;
    const end = (this.angle + QhInteractionRules.spinnerSweepDegrees) * Math.PI / 180;
    this.context.arc(center, center, radius, start, end, false);
    this.context.stroke();
  }

  build() {
    Canvas(this.context)
      .width(this.diameter)
      .height(this.diameter)
      .onReady(() => {
        this.draw();
        this.start();
      })
  }
}
