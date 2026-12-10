/** Pure relative-time formatting for the assistant conversation list. */
export class AgentTimeFormat {
  /**
   * Missing or non-positive timestamps are unknown. Up to and including the first minute (or
   * any future value from clock skew) reads as 刚刚; the first hour shows minutes; older
   * values show the local calendar date. Mirrors the Android `AgentTimeFormat`.
   */
  static relative(updatedAt: number, now: number = Date.now()): string {
    if (!(updatedAt > 0)) {
      return '未知时间';
    }
    const elapsed = now - updatedAt;
    if (elapsed <= 60000) {
      return '刚刚';
    }
    const minutes = Math.floor(elapsed / 60000);
    if (minutes < 60) {
      return `${minutes} 分钟前`;
    }
    const date = new Date(updatedAt);
    return `${date.getFullYear()}年${date.getMonth() + 1}月${date.getDate()}日`;
  }
}
