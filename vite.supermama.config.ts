import { defineConfig } from "vite";
import react from "@vitejs/plugin-react-swc";
import path from "path";

// Web-only super.anacan.az bundle: the Supermama CRM (supermama-crm.html) and the website request form
// (supermama-widget.html, framed by /widget/embed.js). Never used by native builds or the consumer app bundle,
// and not passed through the consumer i18n plugin (the CRM is Azerbaijani; the form carries its own az/ru/en copy).
export default defineConfig({
  plugins: [react()],
  json: { stringify: true, namedExports: false },
  publicDir: "supermama-public",
  define: {
    "import.meta.env.VITE_NATIVE_BUILD": JSON.stringify("false"),
  },
  build: {
    outDir: "dist-supermama",
    emptyOutDir: true,
    assetsDir: "assets",
    rollupOptions: {
      input: {
        crm: path.resolve(__dirname, "supermama-crm.html"),
        widget: path.resolve(__dirname, "supermama-widget.html"),
      },
    },
  },
  resolve: {
    alias: {
      "@": path.resolve(__dirname, "./src"),
    },
  },
});
