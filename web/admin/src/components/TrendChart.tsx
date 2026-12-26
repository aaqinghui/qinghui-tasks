import { useEffect, useRef } from "react";
import * as echarts from "echarts/core";
import { LineChart } from "echarts/charts";
import { GridComponent, LegendComponent, TooltipComponent } from "echarts/components";
import { CanvasRenderer } from "echarts/renderers";

echarts.use([LineChart, GridComponent, LegendComponent, TooltipComponent, CanvasRenderer]);

export function TrendChart({
  dates,
  registrations,
  calls,
  errors
}: {
  dates: string[];
  registrations: number[];
  calls: number[];
  errors: number[];
}) {
  const element = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!element.current) {
      return;
    }
    const chart = echarts.init(element.current);
    chart.setOption({
        animationDuration: 240,
        color: ["#4D6EF5", "#4FAF91", "#E26966"],
        grid: { left: 36, right: 20, top: 36, bottom: 28 },
        tooltip: { trigger: "axis" },
        legend: {
          top: 0,
          right: 0,
          data: ["注册", "CLI 调用", "调用失败"],
          textStyle: { color: "#8B93A7", fontSize: 12 }
        },
        xAxis: {
          type: "category",
          boundaryGap: false,
          data: dates.map((date) => date.slice(5)),
          axisLine: { lineStyle: { color: "#E8EBF2" } },
          axisLabel: { color: "#8B93A7" }
        },
        yAxis: {
          type: "value",
          axisLabel: { color: "#8B93A7" },
          splitLine: { lineStyle: { color: "#E8EBF2" } }
        },
        series: [
          {
            name: "注册",
            type: "line",
            smooth: true,
            symbol: "circle",
            symbolSize: 5,
            data: registrations
          },
          {
            name: "CLI 调用",
            type: "line",
            smooth: true,
            symbol: "none",
            areaStyle: { opacity: 0.08 },
            data: calls
          },
          {
            name: "调用失败",
            type: "line",
            smooth: true,
            symbol: "none",
            data: errors
          }
        ]
      });
    const observer = new ResizeObserver(() => chart.resize());
    observer.observe(element.current);
    return () => {
      observer.disconnect();
      chart.dispose();
    };
  }, [calls, dates, errors, registrations]);

  return <div ref={element} style={{ height: 300, width: "100%" }} />;
}
