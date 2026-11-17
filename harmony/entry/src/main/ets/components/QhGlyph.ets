import { QhIcon } from './QhIcon';
import { legacyQhGlyphName } from '../data/IconSemantics';

@ComponentV2
export struct QhGlyph {
  @Param kind: string = 'add';
  @Param color: string = '';
  @Param glyphSize: number = 24;

  build() {
    QhIcon({
      name: legacyQhGlyphName(this.kind),
      color: this.color,
      iconSize: this.glyphSize
    })
  }
}
