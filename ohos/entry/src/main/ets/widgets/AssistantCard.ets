// Stable entry for the assistant Form Kit placement.
// Only its own sanitized active window is delivered to the card.
// All durable intent validation stays in the app and form extension.
import { DesktopTile } from './DesktopTile';

const local = new LocalStorage();

@Entry(local)
@Component
struct AssistantCard {
  @LocalStorageProp('content') content: string = '';
  build() {
    Stack() {
      DesktopTile({ content: this.content })
    }.width('100%').height('100%')
  }
}
