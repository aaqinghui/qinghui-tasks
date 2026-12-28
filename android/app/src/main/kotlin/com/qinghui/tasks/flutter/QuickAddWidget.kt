// Stable component used by already-pinned quick-entry cards.
// The placement's guard routes to Dart, where the target list is rechecked.
// This provider never reads or creates tasks.
package com.qinghui.tasks.flutter

class QuickAddWidgetProvider : DeskProvider("quickAdd")
