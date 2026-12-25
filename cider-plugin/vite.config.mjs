import { defineConfig } from "vite";
import { plugin } from "./src/plugin.config.js";

// Cider loads a plugin as one ES module next to a plugin.yml.
export default defineConfig({
  plugins: [
    {
      name: "plugin-manifest",
      generateBundle() {
        const lines = Object.entries(plugin)
          .map(([key, value]) => `${key}: ${JSON.stringify(value)}`);
        lines.push("entry:", "  plugin.js:", "    type: main");
        this.emitFile({ type: "asset", fileName: "plugin.yml", source: lines.join("\n") + "\n" });
      },
    },
  ],
  define: { "process.env.NODE_ENV": JSON.stringify("production") },
  build: {
    lib: { entry: "src/main.js", formats: ["es"], fileName: () => "plugin.js" },
    target: ["es2022", "chrome108"],
  },
});
