/// <reference types="vitest/config" />
import { defineConfig, loadEnv } from "vite";
import { createAdminHandler } from "./server/adminProxy.mjs";
import react from "@vitejs/plugin-react";
import { resolveAppMode } from "./src/config/mode.ts";

export default defineConfig(({ command, mode }) => ({
  plugins: [react(), { name: "wayfinder-admin-server", configureServer(server) { const handler = createAdminHandler({...loadEnv(mode,process.cwd(),""),NODE_ENV:"development"}); server.middlewares.use((req,res,next)=>{if(req.url?.startsWith("/api/admin/"))void handler(req,res);else next();}); } }],
  // Remove backend settings from the Demo bundle even if .env.local has Live values.
  define: (command === "build" || mode !== "test") && resolveAppMode(loadEnv(mode, process.cwd()).VITE_DEMO_MODE) === "demo" ? {
    "import.meta.env.VITE_SUPABASE_URL": '""',
    "import.meta.env.VITE_SUPABASE_ANON_KEY": '""',
    "import.meta.env.VITE_MAPTILER_KEY": '""',
  } : undefined,
  build: {
    rolldownOptions: {
      input: { main: "index.html", campusPreview: "campus-preview.html" },
      output: {
        // The OCR worker requests this language file by name.
        assetFileNames: asset => asset.names.includes("eng.traineddata.gz")
          ? "assets/eng.traineddata.gz" : "assets/[name]-[hash][extname]",
      },
    },
  },
  server: { host: true },
  test: {
    environment: "jsdom",
    globals: true,
    setupFiles: ["./src/test-setup.ts"],
    css: false,
    // Each findBy* step may wait 3 s (src/test-setup.ts), so the 5 s default failed multi-step UI flows on a
    // busy machine (e.g. while `flutter test` runs) although every assertion passed; unloaded they take < 1 s.
    // The live-mode map tests' beforeEach resets modules and re-imports the whole app; cold and under the same load
    // that exceeded the 10 s hook default. PGlite migration tests set their own 30–60 s limits.
    testTimeout: 20_000,
    hookTimeout: 20_000,
    // Tests must never read .env.local or touch a real Supabase project. Individual tests opt in with vi.stubEnv.
    env: { VITE_SUPABASE_URL: "", VITE_SUPABASE_ANON_KEY: "", VITE_MAPTILER_KEY: "", VITE_DEMO_MODE: "false" },
  },
}));
