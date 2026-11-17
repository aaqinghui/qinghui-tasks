import { common2D, drawing } from '@kit.ArkGraphics2D';
import { parseQhHexColor, QhRgba } from '../data/IconColor';
import { qhIconResource } from './QhIconCatalog';

@ComponentV2
export struct QhIcon {
  @Param name: string = 'info';
  @Param color: string = '';
  @Param iconSize: number = 24;

  private tintFilter(): DrawingColorFilter {
    const rgba: QhRgba = parseQhHexColor(this.color);
    const tint: common2D.Color = {
      alpha: rgba.alpha,
      red: rgba.red,
      green: rgba.green,
      blue: rgba.blue
    };
    return drawing.ColorFilter.createBlendModeColorFilter(
      tint,
      drawing.BlendMode.SRC_IN
    );
  }

  build() {
    Image(qhIconResource(this.name))
      .width(this.iconSize)
      .height(this.iconSize)
      .objectFit(ImageFit.Contain)
      .colorFilter(this.tintFilter())
      .draggable(false)
      .accessibilityLevel('no')
  }
}
