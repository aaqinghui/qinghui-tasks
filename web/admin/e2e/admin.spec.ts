import { expect, test } from "@playwright/test";

const email = process.env.ADMIN_E2E_EMAIL;
const password = process.env.ADMIN_E2E_PASSWORD;

test("管理员可以查看总览、用户和 CLI 调用审计", async ({ page }) => {
  test.skip(!email || !password, "设置 ADMIN_E2E_EMAIL / ADMIN_E2E_PASSWORD 后运行真实后台验收");
  await page.goto("/admin/login");
  await page.getByPlaceholder("owner@example.com").fill(email!);
  await page.getByPlaceholder("输入管理员密码").fill(password!);
  await page.getByRole("button", { name: "进入管理后台" }).click();
  await expect(page).toHaveURL(/\/admin$/);
  await expect(page.getByRole("heading", { name: "实例总览" })).toBeVisible();

  await page.getByRole("menuitem", { name: "用户" }).click();
  await expect(page.getByRole("heading", { name: "用户" })).toBeVisible();

  await page.getByRole("menuitem", { name: "CLI 调用" }).click();
  await expect(page.getByRole("heading", { name: "CLI 调用" })).toBeVisible();
  await expect(page.getByText("不保存任务正文或自然语言原文")).toBeVisible();
});

test("设备授权页可通过链接预填确认码", async ({ page }) => {
  await page.goto("/device?code=ABCD-EFGH");
  await expect(page.getByRole("heading", { name: "登录一台设备" })).toBeVisible();
  await expect(page.getByPlaceholder("ABCD-EFGH")).toHaveValue("ABCD-EFGH");
  await expect(page.getByText("登录成功即授权发起请求的 CLI 设备")).toBeVisible();
});
