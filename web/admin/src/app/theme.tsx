import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from "react";
import { ConfigProvider, theme } from "antd";
import zhCN from "antd/locale/zh_CN";

type ThemeMode = {
  dark: boolean;
  toggle: () => void;
};

const ThemeModeContext = createContext<ThemeMode | null>(null);

export function ThemeModeProvider({ children }: { children: ReactNode }) {
  const [dark, setDark] = useState(() => localStorage.getItem("qinghui-admin-theme") === "dark");

  useEffect(() => {
    document.documentElement.dataset.theme = dark ? "dark" : "light";
    localStorage.setItem("qinghui-admin-theme", dark ? "dark" : "light");
  }, [dark]);

  const value = useMemo(
    () => ({ dark, toggle: () => setDark((current) => !current) }),
    [dark]
  );

  return (
    <ThemeModeContext.Provider value={value}>
      <ConfigProvider
        locale={zhCN}
        theme={{
          algorithm: dark ? theme.darkAlgorithm : theme.defaultAlgorithm,
          token: {
            colorPrimary: "#4D6EF5",
            colorInfo: "#4D6EF5",
            borderRadius: 12,
            fontFamily:
              '-apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Hiragino Sans GB", sans-serif'
          }
        }}
      >
        {children}
      </ConfigProvider>
    </ThemeModeContext.Provider>
  );
}

export function useThemeMode(): ThemeMode {
  const value = useContext(ThemeModeContext);
  if (!value) {
    throw new Error("ThemeModeProvider is missing");
  }
  return value;
}
