import { defineTool } from "@earendil-works/pi-durable";
import { obj } from "@earendil-works/pi-schema";
import { currentTimeData } from "./instructions.mjs";

export const CURRENT_TIME_TOOL_NAME = "current_time";

/**
 * The read-only clock tool. It runs inside the shared runtime (no native bridge, no approval)
 * and reads the instant per call. `readConfig` and `now` are injectable so tests can pin both.
 */
export function createCurrentTimeTool(options = {}) {
  const readConfig = typeof options.readConfig === "function" ? options.readConfig : () => ({});
  const now = typeof options.now === "function" ? options.now : () => new Date();
  return defineTool({
    name: CURRENT_TIME_TOOL_NAME,
    description: "读取当前日期、时间、星期和时区。涉及今天、明天、下周或任何相对日期时先调用，不要凭记忆推断。",
    parameters: obj({}),
    replay: "safe",
    execute: async () => {
      const config = readConfig();
      const data = currentTimeData(
        config && typeof config === "object" ? config : {},
        now(),
      );
      return {
        output: [{ type: "text", text: JSON.stringify(data) }],
        details: data,
      };
    },
  });
}
