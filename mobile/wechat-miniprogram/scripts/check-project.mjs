import { existsSync, readFileSync, readdirSync } from "node:fs";
import { dirname, join, resolve } from "node:path";

function config(path) { return JSON.parse(readFileSync(path, "utf8")); }
function quartet(path) {
  for (const extension of ["js", "json", "wxml", "wxss"]) {
    if (!existsSync(`${path}.${extension}`)) throw new Error(`缺少 ${path}.${extension}`);
  }
  components(`${path}.json`);
}
function components(path) {
  for (const target of Object.values(config(path).usingComponents || {})) {
    const component = target.startsWith("/") ? target.slice(1) : resolve(dirname(path), target);
    if (!existsSync(`${component}.json`)) throw new Error(`${path} 引用不存在的组件 ${target}`);
  }
}

const app = config("app.json");
config("project.config.json");
config(app.sitemapLocation);
components("app.json");
for (const path of app.pages) quartet(path);
for (const name of readdirSync("components")) quartet(join("components", name, "index"));
if (app.tabBar.custom) quartet("custom-tab-bar/index");
for (const tab of app.tabBar.list) {
  if (!app.pages.includes(tab.pagePath)) throw new Error(`未注册底栏页 ${tab.pagePath}`);
}
console.log("✓ 工程配置、页面及组件检查通过");
